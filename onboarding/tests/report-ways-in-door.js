// The sales report's door and migration 110 together, on a LOCAL PostgreSQL stand-in only (never the live project): the real handler
// (fn/sales_report_handler.ts) with the real functions behind it. Nothing is sent: the emails and texts are kept in a list.
//   same     a phone does one long list of things (signs up; send it again, past its limit; another email by the old way and by the form with its old
//            code; address, timing, own home, call with a mobile, texts on, changed, stopped and on again; opens its report between) with an email that
//            is new, and with one in every other state an email can be in, before it signs up or while it is on its report: every answer (status, body,
//            keys and values, but for this run's own email and mobile; and of a code, which of the phone's it is) is the same as for the new one, to the byte.
//   greet    the email itself: "Hi there" once two names have given one email, the name otherwise.
//   limits   one network presses everything it can, in 400 random steps over what counts as one day: never more than the form's 10 sign-ups, leads or
//            emails; and one address gets 3 emails a day, from 40 networks by every way there is.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default lv_tpl), as report-ways-in-race.js does. RW_MIGRATION: another file in place of 110
// (to see it fail on an older one). Run: TZ=Pacific/Auckland node onboarding/tests/report-ways-in-door.js
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'lv_tpl', DB = 'rwdoor_' + process.pid, cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const errs = [], out = { same: {}, greet: {}, limits: {} }, ok = (c, m) => { if (!c) errs.push(m); };

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  const p = spawn(P0, [...PA, '-d', DB, '-Atq'], { cwd: '/tmp' }); let o = '', e = '', done = null, k = 0;
  p.stderr.on('data', d => { e += d; }); p.stdout.on('data', d => { o += d; if (done) done(); });
  const q = sql => new Promise(res => { const mark = '~~' + (++k) + '~~'; o = ''; e = ''; done = () => { if (!o.includes(mark)) return; done = null; const r = o.slice(0, o.indexOf(mark)).trim(); setTimeout(() => res({ o: r, e: e.trim() }), e ? 5 : 0); }; p.stdin.write(sql + '\n;\n\\warn\n\\echo ' + mark + '\n'); });
  const q1 = async s => { const r = await q(s); if (/ERROR/.test(r.e)) throw new Error(r.e + ' in ' + s.slice(0, 200)); return r.o; };
  try {
    await q1(fs.readFileSync(process.env.RW_MIGRATION || path.join(__dirname, '..', 'migrations', '110_report_ways_in.sql'), 'utf8'));
    await q1(`update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id; delete from public.offer_hits where kind like 'report%';
      insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rwvale', current_date - 9, 600000, 'other', '20 Rwexample Street', 12, now() - interval '2 days'), ('Rwhill', current_date - 9, 600000, 'other', '2 Rwhill Road', 12, now() - interval '2 days'); delete from public.report_cache where id = 1; select public.report_cache_fresh() is null;`);
    const H = await import(path.join(__dirname, '..', '..', 'fn', 'sales_report_handler.ts'));
    const lit = v => v === null || v === undefined ? 'null' : Array.isArray(v) ? `'{${v.join(',')}}'` : `'${(typeof v === 'object' ? JSON.stringify(v) : String(v)).replace(/'/g, "''")}'`;
    let mails = [], texts = [];
    const rpc = async (fn, args) => {
      const r = await q(`select to_jsonb(public.${fn}(${Object.entries(args).map(([a, v]) => a + ' => ' + lit(v)).join(', ')}))`), m = /ERROR:\s+(.*)/.exec(r.e);
      return m ? { data: null, error: { message: m[1] } } : { data: r.o ? JSON.parse(r.o) : null, error: null };
    };
    const h = H.makeHandler({ cors: {}, rpc, sign: async () => ({}), mail: async (kind, m) => { mails.push([kind, m]); }, signupMs: 0, linkWaitMs: 50,
      texts: { ready: () => true, send: async m => { texts.push(m); await rpc('text_log_result', { p_id: m.log_id, p_provider: 'rw' + texts.length, p_error: null }); return { ok: true }; }, replies: async () => [], confirm: async () => true } });
    const door = async (ip, body) => { const r = await h(new Request('https://rw.example.com/f', { method: 'POST', headers: { 'Content-Type': 'application/json', 'x-forwarded-for': ip }, body: JSON.stringify(body) })); return { status: r.status, body: await r.json() }; };
    const stamp = () => q1(`select public.report_stamp(((extract(epoch from clock_timestamp()) - 60) * 1000)::bigint)`);
    let ipn = 0; const ip = () => { ipn++; return `203.${(ipn >> 8) & 255}.${ipn & 255}.9`; };
    const sign = async (net, fn, ln, email, old) => door(net, { action: 'signup', now: true, first_name: fn, last_name: ln, email, stamp: await stamp(), ...(old ? { old } : {}) });
    const linkTo = em => { const m = mails.filter(x => x[0] === 'sales_report_link' && x[1].to === em).pop(); return m ? /#r=([A-Za-z0-9_-]{43})/.exec(m[1].html)[1] : ''; };
    const close = em => q1(`update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id in (select lead_id from public.report_signups where email_ask = '${em}')`);
    const old_ = () => q1(`update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days'; delete from public.offer_hits where kind = 'report_texts'`);   // (as if days had gone by, for the texts' own limits)
    const tapText = async () => { const m = /\?s=([A-Za-z0-9_-]{12})/.exec(JSON.stringify(texts[texts.length - 1]) || ''); return m ? door(ip(), { action: 'text_open', code: m[1] }) : null; };

    // the states: before (the email is already so when the phone gives it), during (it becomes so while the phone is on its report)
    const gave = async (t, n, o) => { await door(ip(), { action: 'more', token: t, address: '77 Rwowner Street, Rwvale', timing: 'watching', own: 'elsewhere', away: 'yes', call: true, mobile: `029 9998 ${n}1` }); await old_(); await door(ip(), { action: 'texts', token: t, suburbs: ['Rwhill'], mobile: `029 9998 ${n}2` }); await tapText(); if (o.stop) await door(ip(), { action: 'texts', token: t, stop: true }); };
    const owner = async (em, n, o) => {   // someone else gives the email first
      const w = await sign(ip(), o.fn || 'Rwjane', o.ln || 'Rwdoor', em);
      if (o.open) await door(ip(), { action: 'report', token: linkTo(em), mine: o.mine ? w.body.token : undefined });
      if (o.gave) await gave(w.body.token, n, o);
      if (o.close) await close(em);
    };
    const later = async (em, n, o) => { if (o.also) await sign(ip(), o.also, 'Rwother', em); if (o.open) await door(ip(), { action: 'report', token: linkTo(em) }); if (o.gave) await gave(linkTo(em), n, o); if (o.close) await close(em); };
    const states = [['new', null, null],
      ['known, not confirmed', {}, null], ['known, confirmed', { open: true, mine: true }, null], ['known, its link opened elsewhere', { open: true }, null], ['known, answers, call and texts given', { open: true, mine: true, gave: true }, null],
      ['known, texts stopped', { open: true, mine: true, gave: true, stop: true }, null], ['another name, not confirmed', { fn: 'Rwbob', ln: 'Rwother' }, null], ['another name, confirmed', { fn: 'Rwbob', ln: 'Rwother', open: true, mine: true, gave: true }, null],
      ['closed lead', { close: true }, null], ['closed lead, confirmed', { open: true, mine: true, gave: true, close: true }, null], ['closed lead, another name', { fn: 'Rwbob', ln: 'Rwother', open: true, close: true }, null],
      ['given by another phone meanwhile', null, { also: 'Rwbob' }], ['opened elsewhere meanwhile', null, { open: true }], ['opened, answered and texts on meanwhile', null, { open: true, gave: true }], ['opened, texts stopped meanwhile', null, { open: true, gave: true, stop: true }],
      ['opened by another name meanwhile', null, { also: 'Rwbob', open: true }], ['lead closed meanwhile', null, { close: true }], ['opened, then closed meanwhile', null, { open: true, close: true }]];
    let base = null; const names = [];
    for (let i = 0; i < states.length; i++) {
      const [name, before, during] = states[i], n = String(100 + i), em = `rw-door${n}@example.com`, em2 = `rw-door${n}b@example.com`, em3 = `rw-door${n}c@example.com`, mob = `029 9999 ${n}1`, mob2 = `029 9999 ${n}2`;
      await q1(`delete from public.offer_hits where kind like 'report%'`); await old_(); mails = [];
      if (before) await owner(em, n, before);
      const net = ip(), log = []; let tok = '', tok2 = '';
      const step = async (label, body, net_) => { const r = await door(net_ || net, body); log.push([label, r.status, r.body]); return r.body; };
      tok = (await step('sign up', { action: 'signup', now: true, first_name: 'Rwjane', last_name: 'Rwdoor', email: em, stamp: await stamp() })).token;
      await step('open', { action: 'report', token: tok });
      if (during) await later(em, n, during);
      await step('open again', { action: 'report', token: tok });
      await step('another email, the old way', { action: 'text_email', token: tok, email: em2 });
      for (let a = 1; a <= 4; a++) await step('send it again ' + a, { action: 'text_email', token: tok, email: a === 2 ? em.toUpperCase() : em });
      tok2 = (await step('another email, by the form', { action: 'signup', now: true, first_name: 'Rwjane', last_name: 'Rwdoor', email: em3, old: tok, stamp: await stamp() })).token;
      await step('the new report', { action: 'report', token: tok2 });
      await step('the old one, still there', { action: 'report', token: tok });
      await step('timing', { action: 'more', token: tok, timing: 'soon' }); await step('address', { action: 'more', token: tok, address: '9 Rwdoor Road, Rwvale' }); await step('own home', { action: 'more', token: tok, own: 'here', own_in: 'Rwvale', away: 'no' });
      await step('market update', { action: 'more', token: tok, consent: true });
      await step('call', { action: 'more', token: tok, call: true, mobile: mob }); await step('call again', { action: 'more', token: tok, call: true, mobile: mob });
      await step('texts stop, none asked for', { action: 'texts', token: tok, stop: true }); await old_();
      await step('texts on', { action: 'texts', token: tok, suburbs: ['Rwvale'], mobile: mob2 }); await step('open', { action: 'report', token: tok }); await old_(); await step('more suburbs', { action: 'texts', token: tok, suburbs: ['Rwvale', 'Rwhill'] });
      await step('texts stop', { action: 'texts', token: tok, stop: true }); await step('open', { action: 'report', token: tok }); await old_(); await step('texts on again', { action: 'texts', token: tok, suburbs: ['Rwhill'] }); const tapped = await tapText(); log.push(['the text\'s link', tapped && tapped.status, tapped && tapped.body]);
      await step('stopped once checked', { action: 'texts', token: tok, stop: true }); await step('open', { action: 'report', token: tok }); await step('a bad email', { action: 'text_email', token: tok, email: 'nope' }); await step('photos', { action: 'photos', token: tok, ids: [], suburb: 'Rwvale' });
      await step('open, from another network', { action: 'report', token: tok }, ip());
      const seen = log.map(([l, s, b]) => [l, s, JSON.stringify(b).split(tok).join('CODE').split(tok2).join('CODE2').replace(/"token":"[A-Za-z0-9_-]{43}"/g, '"token":"ANOTHER"').split(em3).join('EMAIL3').split(em2).join('EMAIL2').split(em).join('EMAIL').split(mob).join('MOBILE').split(mob2).join('MOBILE2')]);
      ok(!JSON.stringify(seen).includes('Rwbob') && !JSON.stringify(seen).includes('9998') && !JSON.stringify(seen).includes('Rwowner'), name + ': nothing of anyone else\'s');
      if (!base) { base = seen; out.same.steps = seen.length; out.same.answers = seen.map(([l, s, b]) => l + ': ' + s + ' ' + (/"reason":"[^"]*"|"error":"[^"]*"/.exec(b) || ['ok'])[0]); ok(seen.filter(x => /"ok":true/.test(x[2])).length >= 24, 'the new one\'s own answers are answers'); }
      const diff = seen.map((x, j) => JSON.stringify(x) === JSON.stringify(base[j]) ? null : { step: x[0], got: x[2].slice(0, 1500), new_: base[j][2].slice(0, 1500), s: [x[1], base[j][1]] }).filter(Boolean);
      ok(!diff.length, 'same, ' + name + ': ' + diff.map(d => d.step).join(', ')); if (diff.length) { out.same[name] = diff.slice(0, 3); } else names.push(name);
      const w = before || during || {}, rec = await q1(`select coalesce((select status || '|' || (consent_words is not null) || '|' || public.report_text_page_stopped(mobile_e164) from public.report_texts where mobile = '029 9998 ${n}2'), 'none') || '|' || coalesce((select string_agg(status, ',') from public.leads where id in (select lead_id from public.report_signups where email_ask = '${em}')), '')`);
      ok(rec.startsWith(w.stop ? 'stopped|true|true|' : w.gave ? 'checked|true|false|' : 'none|') && rec.includes('closed') === !!w.close, 'what the other person gave is as they left it, ' + name + ': ' + rec);
      const hi = mails.filter(x => x[0] === 'sales_report_link' && x[1].to === em).map(x => /<p>Hi ([^,]*),/.exec(x[1].html)[1]); out.greet[name] = hi.join(', ');
      const two = (before && before.fn) || (during && during.also); ok(hi.length <= 3 && hi.length >= 1 && (two ? hi.every((g, j) => g === (j === 0 ? (before ? 'Rwbob' : 'Rwjane') : 'there')) : hi.every(g => g === 'Rwjane')), 'greet, ' + name + ': ' + hi.join(', '));
    }
    out.same.like_new = names;

    // one network, one day
    await q1(`delete from public.offer_hits where kind like 'report%'`); mails = [];
    const rows = async () => (await q1(`select (select count(*) from public.report_signups) || '|' || (select count(*) from public.leads)`)).split('|').map(Number);
    const [r0, l0] = await rows(), have = [], net = '198.51.100.7'; let seed = 7; const rnd = n => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor(seed / 65536) % n; };
    for (let i = 0; i < 400; i++) {
      const t = have.length ? have[rnd(have.length)] : { token: 'A'.repeat(43), em: 'rw-none@example.com' }, em = `rw-lim${i}@example.com`; let r;
      const what = rnd(6);
      if (what <= 1) { r = await sign(net, 'Rwlimit', 'Rwlimit', em, what ? t.token : ''); if (r.body.token) have.push({ token: r.body.token, em }); }
      else if (what === 2) await door(net, { action: 'text_email', token: t.token, email: t.em });
      else if (what === 3) { r = await door(net, { action: 'text_email', token: t.token, email: em }); if (r.body.ok && r.body.token) t.em = em; }
      else if (what === 4) await door(net, { action: 'more', token: t.token, timing: ['soon', 'year'][rnd(2)], call: true, mobile: '029 9999 ' + (3000 + i) });
      else { r = await door(net, { action: 'text_signup', first_name: 'Rwlimit', last_name: 'Rwlimit', mobile: '029 9997 ' + (3000 + i), suburbs: ['Rwvale'], stamp: await stamp() }); const o_ = r.body.ok && await tapText(); if (o_ && o_.body.token) have.push({ token: o_.body.token, em }); }
      await q1(`update public.offer_hits set at = at - interval '3 minutes' where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days'`);   // (400 steps, 20 hours)
    }
    const [r1, l1] = await rows(), sent = mails.filter(x => x[0] === 'sales_report_link').length; out.limits.one_network = { sign_ups: r1 - r0, leads: l1 - l0, emails: sent };
    ok(r1 - r0 <= 10 && l1 - l0 <= 10 && sent <= 10 && sent > 0, 'one network: ' + JSON.stringify(out.limits.one_network));
    await q1(`delete from public.offer_hits where kind like 'report%'`); mails = []; let last = '';
    for (let i = 0; i < 20; i++) {
      const w = await sign(ip(), i % 3 ? 'Rwaim' : 'Rwelse', 'Rwaim', 'rw-aim@example.com', last); last = w.body.token || last;
      await door(ip(), { action: 'text_email', token: last, email: 'rw-aim@example.com' }); const other = await sign(ip(), 'Rwaim', 'Rwaim', `rw-aim${i}@example.com`); await door(ip(), { action: 'text_email', token: other.body.token, email: 'rw-aim@example.com' });
    }
    out.limits.one_address = mails.filter(x => x[1].to === 'rw-aim@example.com').length; ok(out.limits.one_address === 3, 'one address: ' + out.limits.one_address);
  } catch (x) { errs.push('crashed: ' + (x.stack || x)); }
  finally { p.stdin.end('\\q\n'); await new Promise(r => p.on('close', r)); try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (x) { errs.push('could not drop ' + DB); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exitCode = errs.length ? 1 : 0;
})();
