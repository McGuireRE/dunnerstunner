// The questions between an appraisal's pages (128; Tim, 31 December 2026: "any questions are intended to popup and be a gate/wall for the subsequent page").
// The rules and the standard questions are asks-core.js's (ASK). Nothing here is in the appraisal's own drawing: it goes on the page around it.
//   const AKU = window.ASKUI(H)
//     .attach(o)    puts the popups on a drawn appraisal: { doc, mode: 'tim' (presenting) | 'vendor' | 'preview', keep, read(), save(k, v), gate(p), fee(p), names(), open(), reach, proceed(b, say) }
//     .sends(L)     what is kept on the device goes from any page once it can          .unsent(keep)   how many answers are still here
//     .defaults()   his page of default questions          .set(id, back)   one appraisal's own (back: where Done goes)
//     .editor(host, o)   the same editor inside another page: { id } for an appraisal's own, nothing for his defaults
(function () {
  window.ASKUI = function (H) {
    const A = window.ASK, { $, esc, sb } = H, nm = s => `<span translate="no">${esc(s)}</span>`, cap = t => t.charAt(0).toUpperCase() + t.slice(1), one = s => String(s || '').replace(/\s+/g, ' ').trim();
    const said = e => String((e && e.message) || 'please try again').replace(/\.?$/, '.');

    /* ── what is said and not saved yet, kept on this device until it has gone ── */
    const KEEP = 'mreAsks:', kept = { read: k => { try { return JSON.parse(localStorage.getItem(KEEP + k)) || {}; } catch (_) { return {}; } },
      write: (k, v) => { try { if (Object.keys(v.a || {}).length || (v.g || []).length) localStorage.setItem(KEEP + k, JSON.stringify(v)); else localStorage.removeItem(KEEP + k); } catch (_) { } } };
    let NOW = null;   // the one appraisal on the screen
    // an answer said here and not sent, when a different one has been saved since: theirs to settle, never written over
    // tried: what this device had already sent for it, its answer lost on the way, so its own first answer is never taken for somebody else's
    const clash = (p, has) => ![p.was, p.v].concat(p.tried || []).some(x => A.same(x, has)), saves = async f => { try { return await f(); } catch (e) { return { ok: false, offline: H.netErr(e), refused: A.refused(e), why: said(e) }; } };
    // what a read says is saved, for the person or the room it is for. One owner's own, given on their own link, is never on Tim's screen in front of the
    // others (alone: only which they are): it isn't asked again there and isn't shown. The two that decide what is asked next are asked again, as acting on them would tell
    const ALONE = { alone: true }, TELLS = ['pri_spoke', 'pri_met_all'];
    // a popup's record, with when it was said (t). ago: how long it waited here, so a late one never goes over a newer one, and this device's clock needn't be right
    const wire = p => { const o = Object.assign({}, p, { ago: Math.max(0, Date.now() - (p.t || Date.now())) }); delete o.t; return o; };
    const asGates = p => { const o = {}, at = new Date(p.t || Date.now()).toISOString(); if (p.gate) { o[p.gate] = Object.assign({}, p, { at }); delete o[p.gate].gate; } if (p.ready === false || p.quote || p.changed === false) o.changed = { at, no: true }; else if (p.changed) o.changed = { at }; return o; };

    /* what was left unsent by an appraisal no longer on the screen goes as soon as it can, from any page */
    let LINE = null, sweeping = false, again = null, gap = 30000;
    const keepsHere = () => { const L = []; try { for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (k && k.indexOf(KEEP) === 0) L.push(k.slice(KEEP.length)); } } catch (_) { } return L; };
    // what is still here for one appraisal: how many wait for signal, and the ones that won't go by themselves (stuck: 'old', a newer answer has been saved since; 'no', it was refused)
    const unsent = k => { const a = kept.read(k).a || {}, L = Object.keys(a).map(q => ({ key: q, stuck: a[q].stuck || '', q: cap(String((a[q].v || {}).q || '')), says: A.words(a[q].v) })); return { waiting: L.filter(x => !x.stuck).length, stuck: L.filter(x => x.stuck) }; };
    const clear = (k, q) => { const v = kept.read(k); if (v.a) delete v.a[q]; kept.write(k, v); };
    async function sweep() {
      if (sweeping || !LINE) return; clearTimeout(again); const all = keepsHere().filter(k => !(NOW && NOW.keep === k)); if (!all.length) return; const mine = all.filter(k => LINE.mine(k)); let later = !LINE.in(); sweeping = true;
      for (const k of mine) { const l = LINE.line(k); let has = null, sent = 0; try { has = (await l.read()).answers || {}; }
        catch (e) { if (A.refused(e) || (LINE.whole(k) && /^Not found\.?$/.test(e.message || ''))) kept.write(k, {}); else if (!/^Not found\.?$/.test(e.message || '')) later = true; continue; }   // his own, and gone for good: nothing left to save it to. A seller's may be opened to them again: tried once a visit
        const mark = (q, why) => { const v = kept.read(k); if (v.a && v.a[q] && v.a[q].stuck !== why) { v.a[q].stuck = why; kept.write(k, v); sent++; } };
        for (let n = 0; n < 100 && !(NOW && NOW.keep === k); n++) { const P = kept.read(k), a = P.a || {}, g = (P.g || [])[0]; Object.keys(a).filter(x => clash(a[x], has[x])).forEach(x => mark(x, 'old')); const q = Object.keys(a).find(x => a[x].stuck !== 'no' && !clash(a[x], has[x])); if (!q && !g) break; const at = q ? a[q] : g, r = await saves(() => q ? l.save(q, at.v) : l.gate(wire(g)));
          if (!r.ok && !r.refused) { later = true; break; } if (q && !r.ok) { mark(q, 'no'); continue; } sent++; if (q) has[q] = at.v; const now = kept.read(k); if (q) { if ((now.a || {})[q] && A.same(now.a[q].v, at.v)) delete now.a[q]; } else if (now.g && JSON.stringify(now.g[0]) === JSON.stringify(g)) now.g.shift(); kept.write(k, now); }
        if (sent) document.dispatchEvent(new CustomEvent('asks-sent', { detail: k })); }
      sweeping = false; if (later) { again = setTimeout(sweep, gap); gap = Math.min(gap * 2, 600000); } else gap = 30000;
    }
    // L: { in(): someone is signed in, mine(k): it was theirs, whole(k): kept while Tim presented, line(k): { read, save, gate } }
    const sends = L => { LINE = L; setTimeout(sweep, 3000); window.addEventListener('online', sweep); document.addEventListener('visibilitychange', () => { if (!document.hidden) sweep(); }); };

    function attach(o) {
      if (NOW) NOW.stop(); const doc = o.doc.querySelector('.apv-doc'); if (!doc) return null;
      const tim = o.mode === 'tim', look = o.mode === 'preview', live = () => doc.isConnected, pages = () => [...doc.querySelectorAll('.apv-pagetab')].map(b => b.dataset.apvPage);
      // F: what is asked. ans: their answers. G: where they are. draft: something older they typed, put back in its box when a newer answer has come in since
      let F = null, ans = {}, G = {}, draft = {}, names = [], through = false, pop = null, going = null, signal = true, timer = null, dead = false, tries = 0, pend = look ? { a: {}, g: [] } : Object.assign({ a: {}, g: [] }, kept.read(o.keep)), told = null;
      const stash = () => { if (!look) kept.write(o.keep, pend); }, toGo = () => Object.keys(pend.a).filter(k => !pend.a[k].stuck), waiting = () => toGo().length + pend.g.length;

      /* saving: one thing at a time, in the order it was said, behind the page. Nothing waits for it but the fee on a seller's own link */
      const note = () => { const t = told ? told.t : waiting() && going === 'off' ? `Not saved yet. It's kept on this device, and ${signal ? 'saves when there\'s signal' : 'tries again by itself'}.` : ''; const in1 = pop && pop.el.querySelector('[data-ask-note]'); let n = doc.querySelector('[data-ask-saved]'); if (in1 && in1.textContent !== t) in1.textContent = t;
        // on the page itself only while there is something to say, so the page is drawn as it was sent
        if (!t) { if (n) n.remove(); return; } const tabs = doc.querySelector('.apv-pages'); if (!n && tabs) { tabs.insertAdjacentHTML('afterend', '<p class="ask-note no-print" data-ask-saved role="status"></p>'); n = doc.querySelector('[data-ask-saved]'); } if (n && n.textContent !== t) n.textContent = t; };
      async function send() {
        if (look) { pend = { a: {}, g: [] }; return true; } if (going && going !== 'off') return going; clearTimeout(timer);
        going = (async () => {
          // tried before: something newer may have been saved since, by them or by someone else, so look first
          if (tries && toGo().length) { try { had = (await o.read()).answers || {}; newer(); } catch (e) { signal = H.netErr(e); return false; } }
          while (waiting()) { const k = toGo()[0], at = k ? pend.a[k] : pend.g[0]; const r = await saves(() => k ? o.save(k, at.v) : o.gate(wire(at)));
          // after a plain no from the database it is asked again, and stays here, unsent, until it is answered or he clears it. Anything else is tried again
          if (r.ok || r.refused) { if (k) { if (r.ok) had[k] = at.v; if (pend.a[k] === at) { if (r.ok) delete pend.a[k]; else at.stuck = 'no'; } else if (r.ok && pend.a[k]) { pend.a[k].was = at.v; delete pend.a[k].tried; } } else pend.g.shift(); if (!r.ok) lost(k, at, r.why); stash(); } else { signal = !!r.offline; return false; } } return true; })();
        const ok = await going; going = ok ? null : 'off'; tries = ok ? 0 : tries + 1; if (!dead) { note(); if (!ok) timer = setTimeout(send, Math.min(15000 * Math.pow(2, tries - 1), 240000)); } return ok;
      }
      function lost(k, at, why) { const off = /isn.t on this appraisal/.test(why); told = { k: off ? '' : k || '', t: 'One answer didn\'t save: ' + said({ message: why }) }; if (!k || off || !ans[k] || !A.same(ans[k], at.v)) return; draft[k] = at.v; if (had[k]) ans[k] = had[k]; else delete ans[k]; ready(); }
      // kept here, and a different answer saved since: that one stands. Just said, on this page: it is asked again, with what they said still in its box. From an earlier visit (first): it isn't, and his card has it. Either way it stays here, unsent, until it is answered again or he clears it
      function newer(first) { let n = 0; Object.keys(pend.a).forEach(k => { const p = pend.a[k]; if (p.stuck === 'no') { draft[k] = p.v; return; } if (clash(p, had[k])) { if (!first && p.stuck !== 'old') { n++; draft[k] = p.v; delete ans[k]; } p.stuck = 'old'; } else delete p.stuck; }); if (n) { stash(); ready(); } }
      const back = () => { if (waiting()) send(); }, put = (k, v) => { ans[k] = v; delete draft[k]; if (told && (!told.k || told.k === k)) told = null; if (!look) { const p = pend.a[k] && !pend.a[k].stuck ? pend.a[k] : null; pend.a[k] = { v, was: p ? p.was : had[k] || null }; if (p) pend.a[k].tried = (p.tried || []).concat(p.v).slice(-6); stash(); } if (G.changed && ['pri_close', 'pri_o_sign'].includes(k) && v.choice === 'Not today') mark({ changed: false }); else send(); };
      // the last word counts: not ready, or a quote promised, takes back a change of mind
      const at = p => { if (p.gate) { G[p.gate] = Object.assign({}, p); delete G[p.gate].gate; } if (p.ready === false || p.quote || p.changed === false) delete G.changed; else if (p.changed) G.changed = true; };
      const mark = p => { p = Object.assign({ t: Date.now() }, p); at(p); if (!look) { pend.g.push(p); stash(); } send(); };

      /* reading: the set, and what is known. An answer kept here and not sent goes over the saved one, unless a newer one has come in since */
      let had = {}, reading = null;
      const load = () => reading = reading || (async () => { let d; try { d = await o.read(); names = ((await o.names()) || []).map(n => n || 'The other owner'); } catch (e) { reading = null; throw e; } F = Object.assign({}, d.face || { mode: 'none', still: false, qs: [] }, look ? { look } : {}); had = d.answers || {}; ans = Object.assign({}, had); if (tim) (d.alone || []).forEach(k => { if (!TELLS.includes(k)) ans[k] = ALONE; }); G = A.joinGates([d.gates || {}].concat(pend.g.map(asGates)));
        newer(true); toGo().forEach(k => { ans[k] = pend.a[k].v; }); stash(); if (waiting()) send();
        if (basic && !A.waiting(F, 'price', ans, G).length) delete doc.dataset.on; ready(); return true; })();
      // a basic appraisal is one page, unless something is asked before its price: that is read first
      const basic = !look && !doc.dataset.on && doc.dataset.priced !== undefined; if (basic) doc.dataset.on = '1'; load().catch(() => null);

      /* going somewhere: the first popup still to answer on the way opens, then the next, then the page */
      const show = page => { if (basic) { delete doc.dataset.on; const p = doc.querySelector('.apv-page[data-page="price"]'); if (p) p.scrollIntoView({ block: 'start' }); } else H.openPage(doc, page, true); ready(); };
      async function go(page, b, fee) {
        if (!F) { if (b) b.disabled = true; let bad = null; try { await load(); } catch (e) { bad = e; } if (b) b.disabled = false; if (!live()) return; if (bad) return panel({ head: 'This didn\'t open', html: `<p class="ask-say">${H.netErr(bad) ? 'There\'s no signal. Try again when you have it.' : 'Please try again.'}</p>`, go: 'Try again', on: () => { close(); go(page, b, fee); }, less: tim ? ['Carry on without the questions', () => { close(); if (page === '3') o.open(); else show(page); }] : ['Back to the page', () => close()], opener: b }); }
        const g = A.closedOn(F, page, ans, G, pages().length ? pages() : ['1', 'price']); if (g) return ask(g, b, () => go(page, null, fee)); if (page === '3' && (fee || (tim && !through))) return feeNext(b); return page === '3' && tim ? o.open() : show(page);
      }

      /* the fee's own way: what is still to ask, then the separate page if they've agents to see, then who's here and ready to sign */
      function feeNext(b) {
        if (F.mode === 'none') return tim ? (through = true, o.open()) : tellFee({}, b);
        if (A.waiting(F, 'fee', ans, G).length) return ask('fee', b, () => feeNext(b), true);
        if (A.stillSeeing(F, ans) && !G.changed && open('others').some(q => !G.others || (!look && A.needed(F, q) && !ans[q.key]))) return others(0);
        return lastTwo(b);
      }
      async function lastTwo(b) { if (!names.length) { try { names = ((await o.names()) || []).map(n => n || 'The other owner'); } catch (_) { } if (!live()) return; } ask('fee', b, null, false); }
      // who's here, and ready: a yes on both opens the fee, or tells Tim on a seller's own link
      const HERE = { on: [], more: [] }, all = () => names.concat(HERE.more), everyone = () => all().length > 0 && all().every((_, i) => HERE.on[i]);
      function settle(isReady, b) {
        const here = all().filter((_, i) => HERE.on[i]), away = all().filter((_, i) => !HERE.on[i]), ev = everyone(), p = { gate: 'fee', everyone: ev, here, ready: ev ? isReady : null }; if (skips.fee) p.skipped = skips.fee; if (G.changed && isReady !== false) p.changed = true; Object.keys(p).forEach(k => { if (p[k] === null) delete p[k]; });
        if (!tim) return tellFee(p, b);
        mark(p); if (!ev) return notYet(away); if (!isReady) return quote(); through = true; close(); o.open();
      }
      // on a seller's own link the fee stays with Tim: he is told, and the page says so only once he has been
      async function tellFee(p, b) {
        const q = { v: 2, everyone: p.everyone, ready: p.ready, here: names.map((_, i) => i).filter(i => HERE.on[i]), other: HERE.more.map((n, i) => n + (HERE.on[names.length + i] ? '' : ' (can\'t be there)')).join(', ').slice(0, 200), sample: !!HERE.sample, changed: !!p.changed && p.ready !== false, quote: p.quote === true || p.ready === false, skipped: p.skipped || [] }; Object.keys(q).forEach(k => { if (q[k] === undefined) delete q[k]; });
        panel({ head: 'One moment', html: '<p class="ask-say" role="status">Sending...</p>', opener: b, wait: true }); let r = null, e = null; try { r = await o.fee(q); } catch (x) { e = x; } if (!live()) return;
        if (e || !r) return panel({ head: 'That didn\'t go', html: `<p class="ask-say">${H.netErr(e) ? 'There\'s no signal. Try again when you have it.' : esc(said(e))}</p>`, go: 'Try again', on: () => tellFee(p, b), less: ['Not now', () => close()], opener: b });
        if (p.gate) { G.fee = Object.assign({}, p); if (p.ready === false) delete G.changed; } if (q.quote) return quote(true); if (q.everyone === false) return notYet();
        panel({ head: 'Next step: sit down with Tim', html: `<p class="ask-say">Tim has been told, and will be in touch to find a time that suits everyone.${HERE.sample ? ' He\'ll send the sample agreement for your lawyer.' : ''}</p>${o.reach ? `<p class="small">${o.reach}.</p>` : ''}<p class="small" data-ask-pro role="status"></p>`, go: o.proceed && r.yes ? 'Answer a few questions before we meet' : 'Done', on: x => o.proceed && r.yes ? o.proceed(x, t => { const n = pop && pop.el.querySelector('[data-ask-pro]'); if (n) n.textContent = t; }) : close(), less: o.proceed && r.yes ? ['Not now', () => close()] : null, opener: b });
      }
      const notYet = () => panel({ head: 'A note from Tim', html: `<p class="ask-say">${esc(window.SGN.NOT_YET_20)}</p>${o.reach && !tim ? `<p class="small">${o.reach}.</p>` : ''}`, go: 'Something has changed', on: () => lastTwo(), less: ['Back to your campaign', () => close()] });

      /* one question at a time */
      const skips = {}, open = g => A.live(F, g, ans, G).filter(q => ans[q.key] !== ALONE);
      const head = g => (g === 'price' && pages().length && !pages().includes('price') ? A.GATE.campaign : A.GATE[g]).head;   // no price page: nothing says a price is next
      const boxOf = (q, v) => { v = v || {}; const name = `aria-labelledby="askQ"`;
        if (q.type === 'choice') return `<div class="ask-os${q.choices.length > 4 && !q.choices.some(c => c.d) ? ' two' : ''}" role="group" ${name}>${q.choices.map(c => `<button type="button" class="ask-o" data-pick="${esc(c.t)}" aria-pressed="${v.choice === c.t}">${c.d ? `<b>${esc(c.t)}</b><small>${esc(c.d)}</small>` : esc(c.t)}</button>`).join('')}</div>${q.other ? `<input type="text" data-text maxlength="300" placeholder="Something else" aria-label="Something else" autocomplete="off" value="${esc(v.choice ? '' : v.text || '')}">` : ''}`;
        if (q.type === 'many') return `<div class="ask-os" role="group" ${name}>${q.choices.map(c => `<button type="button" class="ask-o" data-tick="${esc(c.t)}" aria-pressed="${(v.choices || []).includes(c.t)}">${c.d ? `<b>${esc(c.t)}</b><small>${esc(c.d)}</small>` : esc(c.t)}</button>`).join('')}</div>`;
        if (q.type === 'money') return `<input type="text" data-money inputmode="numeric" maxlength="12" placeholder="$" autocomplete="off" ${name} value="${v.amount ? A.comma(v.amount) : ''}"><button type="button" class="ask-o" data-pick="${esc(A.NOT_SURE)}" aria-pressed="${v.choice === A.NOT_SURE}">${esc(A.NOT_SURE)}</button>`;
        if (q.type === 'date') return `<input type="date" data-date aria-label="The date" value="${esc(v.date || '')}"><label class="f" for="askWhy">${q.key === 'pri_date' ? 'What happens if it passes?' : 'Anything to add?'}</label><textarea id="askWhy" data-text rows="3" maxlength="2000">${esc(v.text || '')}</textarea><button type="button" class="ask-o" data-pick="${esc(A.NO_DATE)}" aria-pressed="${v.choice === A.NO_DATE}">${esc(A.NO_DATE)}</button>`;
        if (q.type === 'who') return `<div class="ask-os" role="group" ${name}>${all().map((n, i) => `<button type="button" class="ask-o" data-who="${i}" aria-pressed="${!!HERE.on[i]}">${nm(n)}</button>`).join('')}</div><label class="f" for="askMore">Is anyone else deciding?</label><div class="ask-add"><input type="text" id="askMore" maxlength="60" autocomplete="off" placeholder="Their name"><button type="button" class="btn ghost" data-more>Add</button></div>${tim ? '' : `<label class="aps-show"><input type="checkbox" data-sample${HERE.sample ? ' checked' : ''}> We'd like the sample agreement for our lawyer first</label>`}<p class="small">Tim recommends getting legal advice before you sign. You can always take more time.</p>`;
        return `<textarea data-text rows="3" maxlength="2000" ${name}>${esc(v.text || '')}</textarea>`; };
      // what is in the box now, as an answer, or null when there is nothing in it
      const readBox = (el, q) => { const on = s => [...el.querySelectorAll(s + '[aria-pressed="true"]')], t = el.querySelector('[data-text]'), m = el.querySelector('[data-money]'), d = el.querySelector('[data-date]'), v = {};
        if (on('[data-pick]')[0]) v.choice = on('[data-pick]')[0].dataset.pick; v.choices = on('[data-tick]').map(b => b.dataset.tick); if (t) v.text = t.value; if (m) v.amount = +m.value.replace(/[^0-9]/g, '') || 0; if (d) v.date = d.value; return A.answerOf(q, v); };
      // inside a box: a tap, or typing, and what one does to the other. done(): something changed
      function wireBox(el, q, done) {
        const press = (b, v) => b.setAttribute('aria-pressed', String(v)), clearText = () => el.querySelectorAll('[data-text], [data-money], [data-date]').forEach(i => { i.value = ''; });
        el.addEventListener('click', e => { const b = e.target.closest('button'); if (!b) return; const d = b.dataset;
          if ('pick' in d) { const was = b.getAttribute('aria-pressed') === 'true'; el.querySelectorAll('[data-pick]').forEach(x => press(x, false)); press(b, !was); if (!was) clearText(); } else if ('tick' in d) press(b, b.getAttribute('aria-pressed') !== 'true'); else return; done(); });
        el.addEventListener('input', e => { const t = e.target; if (t.matches('[data-money]')) { const n = t.value.replace(/[^0-9]/g, '').slice(0, 9); t.value = n ? A.comma(+n) : ''; } if (t.matches('[data-text], [data-money], [data-date]') && t.value) el.querySelectorAll('[data-pick]').forEach(x => press(x, false)); done(); });
      }
      // own: the fee popup's own questions still waiting; otherwise its last two. then(): once every one is answered
      function ask(gate, opener, then, own) {
        const w0 = A.waiting(F, gate, ans, G).map(q => q.key), first = w0[0]; let at = 0;
        const list = () => { const L = open(gate); return gate !== 'fee' ? L : L.filter(q => own ? !q.keep : q.keep); };
        if (gate !== 'fee' || own) at = Math.max(0, list().findIndex(q => q.key === first)); if (!list().length) return own || gate !== 'fee' ? then() : settle(true, opener);
        if (gate !== 'fee' || own) skips[gate] = (G[gate] && G[gate].skipped || []).slice();
        const step = d => { const L = list(); at += d; if (at < 0) return close(); if (at < L.length) return draw(); if (gate === 'fee' && !own) return settle(true, opener); if (gate !== 'fee') mark({ gate, skipped: skips[gate] }); else if (tim && skips.fee.length) mark({ gate, skipped: skips.fee }); else G.fee = Object.assign({}, G.fee, { skipped: skips.fee }); const f = then; close(true); f(); };
        const draw = () => { const L = list(), q = L[at], who = q.type === 'who', sign = q.key === 'pri_sign', dots = L.length > 1 ? `<div class="ask-dots" role="img" aria-label="Question ${at + 1} of ${L.length}">${L.map((_, n) => `<i${n <= at ? ' class="on"' : ''}></i>`).join('')}</div>` : '';
          panel({ head: at ? '' : head(gate), name: head(gate), dots, html: `${q.lead ? `<p class="ask-lead" id="askL">${esc(q.lead)}</p>` : ''}<h3 class="ask-q" id="askQ" tabindex="-1">${esc(q.lead ? q.text : cap(q.text))}</h3><div data-ask-box>${boxOf(q, ans[q.key] || draft[q.key])}</div>`, go: at === L.length - 1 ? 'Continue' : 'Next', opener, back: () => step(-1), skip: !q.keep && (look || !A.needed(F, q)) ? () => { if (!skips[gate].includes(q.key)) skips[gate].push(q.key); step(1); } : null, skipAs: A.needed(F, q) ? 'Required. Go on without it' : '',
            on: b => { if (who) { const i = pop.el.querySelector('#askMore'), n = one(i.value); if (n) { add(n); return draw(); } return everyone() ? step(1) : settle(null, b); } const v = readBox(box, q); if (!v) return; if (sign) return settle(v.choice === 'Yes', b); skips[gate] = skips[gate].filter(k => k !== q.key); if (!ans[q.key] || !A.same(ans[q.key], v)) put(q.key, v); step(1); } });
          const box = pop.el.querySelector('[data-ask-box]'), next = pop.el.querySelector('[data-ask-go]'), can = () => { next.disabled = who ? !HERE.on.some(Boolean) && !one(pop.el.querySelector('#askMore').value) : !readBox(box, q); }, add = n => { if (HERE.more.length < 4 && !all().includes(n)) { HERE.more.push(n); HERE.on[all().length - 1] = tim; } };
          if (who) { box.addEventListener('click', e => { const b = e.target.closest('button'); if (!b) return; if ('who' in b.dataset) { HERE.on[+b.dataset.who] = !HERE.on[+b.dataset.who]; b.setAttribute('aria-pressed', String(HERE.on[+b.dataset.who])); can(); } else if ('more' in b.dataset) { const i = box.querySelector('#askMore'), n = one(i.value); if (n) { add(n); draw(); pop.el.querySelector('#askMore').focus(); } } }); box.addEventListener('change', e => { if ('sample' in e.target.dataset) HERE.sample = e.target.checked; }); box.addEventListener('input', can); } else wireBox(box, q, can); can(); };
        draw();
      }

      /* the popup itself: one at a time, over the page */
      function panel(p) {
        if (!pop) { const el = document.createElement('div'); el.className = 'ask-ov no-print'; el.dataset.nodirty = '1'; pop = { el, opener: p.opener || document.activeElement, over: document.documentElement.style.overflow }; document.body.appendChild(el); document.documentElement.style.overflow = 'hidden';
          el.addEventListener('keydown', e => { if (e.key === 'Escape') { if (!pop.wait) close(); return; } if (e.key !== 'Tab') return; const f = [...el.querySelectorAll('button:not([disabled]), input, textarea, a[href]')]; if (!f.length) return e.preventDefault(); const at = document.activeElement; if (e.shiftKey && (at === f[0] || !f.includes(at))) { e.preventDefault(); f[f.length - 1].focus(); } else if (!e.shiftKey && at === f[f.length - 1]) { e.preventDefault(); f[0].focus(); } }); }
        pop.wait = !!p.wait; pop.el.innerHTML = `<div class="ask-card" role="dialog" aria-modal="true" aria-label="${esc(p.name || p.head)}">${p.dots || ''}${p.head ? `<h2 class="ask-h" tabindex="-1">${esc(p.head)}</h2>` : ''}${p.html}${p.go ? `<button type="button" class="apv-cp-btn ask-go" data-ask-go>${esc(p.go)}</button>` : ''}<p class="ask-note" data-ask-note role="status"></p>${p.back || p.skip || p.less ? `<div class="ask-foot">${p.back ? '<button type="button" class="ask-lk" data-ask-back>Back</button>' : '<span></span>'}${p.skip ? '<button type="button" class="ask-lk" data-ask-skip>' + (p.skipAs || 'Skip for now') + '</button>' : p.less ? `<button type="button" class="ask-lk" data-ask-less>${esc(p.less[0])}</button>` : ''}</div>` : ''}</div>`;
        const on = (s, f) => { const b = pop.el.querySelector(s); if (b && f) b.addEventListener('click', () => f(b)); }; on('[data-ask-go]', p.on); on('[data-ask-back]', p.back); on('[data-ask-skip]', p.skip); on('[data-ask-less]', p.less && p.less[1]);
        note(); const f = pop.el.querySelector('[tabindex="-1"]'); if (f) f.focus({ preventScroll: true }); pop.el.querySelector('.ask-card').scrollTop = 0;
      }
      function close(on) { if (!pop) return; const p = pop; pop = null; p.el.remove(); document.documentElement.style.overflow = p.over || ''; if (!on && p.opener && p.opener.isConnected) p.opener.focus({ preventScroll: true }); note(); }

      /* the two pages that come and go: for sellers still seeing other agents, and Tim's note about a quote */
      const side = (n, html) => { let p = doc.querySelector(`.apv-page[data-page="${n}"]`); if (!p) { p = document.createElement('div'); p.className = 'apv-page no-print'; p.dataset.page = n; p.dataset.nodirty = '1'; doc.appendChild(p); } const f = p.cloneNode(false); f.innerHTML = html; p.replaceWith(f); return f; };
      const over = n => { close(true); show(n); const h = doc.querySelector(`.apv-page[data-page="${n}"] [tabindex="-1"]`); if (h) h.focus({ preventScroll: true }); };
      function others(at) {
        const all3 = open('others'), steps = [0, 1, 2].filter(s => all3.some(q => q.step === s)); if (!steps.length) return afterOthers(); const L = all3.filter(q => q.step === steps[at]), [h, l] = A.STEPS[steps[at]], end = at === steps.length - 1, mixed = new Set(L.map(q => A.needed(F, q))).size > 1;
        const p = side('others', `<div class="ask-side"><div class="ask-dots" role="img" aria-label="Part ${at + 1} of ${steps.length}">${steps.map((_, n) => `<i${n <= at ? ' class="on"' : ''}></i>`).join('')}</div><h2 class="ask-h" tabindex="-1">${esc(h)}</h2><p class="ask-lead">${esc(l)}</p>${L.map((q, i) => `<div class="ask-sq" data-sq="${i}"><h3 class="ask-q" id="askS${i}">${esc(cap(q.text))}${mixed && !A.needed(F, q) ? ' <small>Optional</small>' : ''}</h3>${boxOf(q, ans[q.key] || draft[q.key]).replace(/aria-labelledby="askQ"/g, `aria-labelledby="askS${i}"`).replace(/askWhy/g, 'askWhy' + i)}</div>`).join('')}<button type="button" class="apv-cp-btn ask-go" data-ask-go>${end ? 'Continue' : 'Next'}</button><p class="ask-note" role="status"></p><div class="ask-foot"><button type="button" class="ask-lk" data-ask-back>Back</button></div></div>`);
        const at2 = i => p.querySelector(`[data-sq="${i}"]`), next = p.querySelector('[data-ask-go]'), can = () => { next.disabled = !look && !L.every((q, i) => !A.needed(F, q) || readBox(at2(i), q)); }; L.forEach((q, i) => wireBox(at2(i), q, can)); can();
        const keep = () => L.forEach((q, i) => { const v = readBox(at2(i), q); if (v && !(ans[q.key] && A.same(ans[q.key], v))) put(q.key, v); });
        next.addEventListener('click', () => { keep(); if (!end) return others(at + 1); mark({ gate: 'others', skipped: all3.filter(q => !ans[q.key]).map(q => q.key) }); afterOthers(); });
        p.querySelector('[data-ask-back]').addEventListener('click', () => { keep(); if (at) return others(at - 1); show('2'); }); over('others');
      }
      function afterOthers() { const s = A.pick(ans, 'pri_o_sign'); if (s === 'Yes' || (tim && s !== 'Not today' && !A.saidNo(ans, G))) { show('2'); return lastTwo(doc.querySelector('[data-fee-ask]')); } if (tim) { mark({ quote: true }); return quote(true); } tellFee(Object.assign({ quote: true }, skips.fee ? { skipped: skips.fee } : {})); }
      function quote(marked) {
        if (!marked) mark({ quote: true });
        const p = side('quote', `<div class="ask-side"><h2 class="ask-h" tabindex="-1">Thank you</h2><p class="ask-say">${esc(A.QUOTE)}</p><p class="ask-say">Tim</p><button type="button" class="apv-cp-btn ask-go" data-apv-nav data-apv-page="2">Back to your campaign</button></div>`); over('quote'); return p;
      }

      /* a change of mind: on the price, the campaign and the quote, for anyone who has said not today */
      function ready() { doc.querySelectorAll('[data-ask-ready]').forEach(b => b.remove()); if (!F || F.mode === 'none' || !A.saidNo(ans, G)) return;
        ['price', '2', 'quote'].forEach(n => { const L = doc.querySelectorAll(`.apv-page[data-page="${n}"]`), p = L[L.length - 1]; if (p) p.insertAdjacentHTML('beforeend', `<button type="button" class="ask-ready no-print" data-ask-ready>${esc(A.READY)}</button>`); }); }
      function changed(b) { G.changed = true; if (tim) mark({ changed: true }); ready(); lastTwo(b.isConnected ? b : doc.querySelector('[data-fee-ask]')); }

      const onTap = e => { const t = e.target.closest ? e.target : null; if (!t) return; const r = t.closest('[data-ask-ready]'), f = t.closest('[data-fee-ask]'), b = t.closest('[data-apv-page]'), stop = () => { e.preventDefault(); e.stopImmediatePropagation(); };
        if (r) { stop(); return changed(r); } if (f) { stop(); return go('3', f, true); } if (!b) return; const to = b.dataset.apvPage;
        // page one is always open, and so is the last one on a seller's own link: it is locked by itself until Tim opens it
        if (look && b.classList.contains('apv-pagetab')) return; if (to === '1' || (to === '3' && !tim)) return; if (F && to !== '3' && !A.closedOn(F, to, ans, G, pages().length ? pages() : ['1', 'price'])) return; if (to === '3' && F && through) return; stop(); go(to, b); };
      doc.addEventListener('click', onTap, true); window.addEventListener('online', back);
      const gone = new MutationObserver(() => { if (!live()) stop(); }); gone.observe(o.doc.parentNode || document.body, { childList: true, subtree: true }); const root = $('#main'); if (root) gone.observe(root, { childList: true });
      function stop() { if (dead) return; dead = true; stash(); clearTimeout(timer); gone.disconnect(); window.removeEventListener('online', back); if (pop) { document.documentElement.style.overflow = pop.over || ''; pop.el.remove(); pop = null; } if (NOW === me) NOW = null; if (!look && waiting()) setTimeout(sweep, 500); }
      const me = { stop, keep: look ? '' : o.keep, flush: send, ask: (g, b) => load().then(() => { ans = {}; G = {}; const L = A.live(F, g, ans, G); if (L.length) ask(g, b, () => close(), g === 'fee'); return L.length; }), get waiting() { return waiting(); } }; NOW = me; return me;
    }

    /* ── his side: where the questions are prepared ── */
    const HEAD = { price: 'Before the price', campaign: 'Before the campaign', fee: 'Before the fee', others: 'If they\'re still seeing other agents' };
    const HOW = q => [q.keep ? 'Always asked: it decides whether the last page opens.' : '', q.type === 'choice' ? q.key === 'pri_spoke' ? 'A No skips the next two.' : 'Tap one' + (q.other ? ', or their own words.' : '.') : q.type === 'many' ? 'Tick any.' : q.type === 'date' ? 'A date and their own words, or "No particular date".' : q.type === 'money' ? 'A dollar figure, or "Not sure yet".' : q.type === 'text' ? 'Their own words.' : '', q.when ? 'Only after a Yes to the one above.' : '', q.key === 'pri_met_all' ? '"Still one or two to go" opens the separate page.' : '', q.tim ? 'Only asked when you\'re presenting.' : '', q.key === 'pri_sign' ? 'Not asked again if they\'ve already said yes.' : ''].filter(Boolean).join(' ');
    const lines = q => q.choices.map(c => c.t + (c.d ? ': ' + c.d : '')).join('\n'), fromLines = (t, d) => t.split('\n').map(one).filter(Boolean).map(x => { const i = d ? x.indexOf(': ') : -1; return i > 0 ? { t: x.slice(0, i), d: x.slice(i + 2) } : { t: x, d: '' }; });
    // o: { id } one appraisal's own, or nothing for his defaults. Saves as he types
    async function editor(host, o) {
      o = o || {}; host.innerHTML = '<p class="small">Loading...</p>'; let S, V = null, said0 = {}, G0 = {}, bad = null;
      try { if (o.id) { const [v, d, r] = await Promise.all([sb.from('appraisal_views').select('id,status,setup,asks,property_id').eq('id', o.id), sb.rpc('agent_ask_defaults'), sb.rpc('agent_ask_read', { p_appraisal: o.id }).then(x => x, () => null)]); if (v.error || d.error) throw v.error || d.error; V = (v.data || [])[0]; if (!V) throw new Error('Not found'); if (r && !r.error && r.data) { said0 = r.data.latest || {}; G0 = A.joinGates([r.data.gates]); }
          V.basic = (V.setup || {}).basic === true; V.pages = window.APPR.isShort(V.setup) ? window.APPR.shortPages(V.setup) : {}; V.off = V.basic && !window.APPR.hasExtra(V.setup, 'ask'); S = A.clean(V.asks || (V.off ? Object.assign({}, d.data, { mode: 'none' }) : d.data)); } else { const d = await sb.rpc('agent_ask_defaults'); if (d.error) throw d.error; S = A.clean(d.data); } } catch (e) { bad = e; }
      if (!host.isConnected) return; if (bad || !S) { host.innerHTML = `<p class="small">${H.netErr(bad) ? 'This needs signal.' : 'This didn\'t open.'}</p><button type="button" class="btn ghost" data-again>Try again</button>`; host.querySelector('[data-again]').addEventListener('click', () => editor(host, o)); return; }
      const sent = !!V && V.status === 'sent', one1 = !!V; let own = !!V && !!V.asks, timer = null, going = Promise.resolve(), saved = JSON.stringify(S), n = 0, bads = [];
      const gates = V && V.basic ? ['price'].concat(V.pages.two ? 'campaign' : [], V.pages.three ? ['fee', 'others'] : []) : A.GATES, find = k => S.qs.find(q => q.key === k), of = g => S.qs.filter(q => q.gate === g), asked = () => S.qs.filter(q => !q.keep && !q.off && !q.known && !q.open && gates.includes(q.gate)), modeOf = () => asked().length && asked().every(q => q.must) ? 'must' : 'skip';
      const note = (t, k) => { const x = host.querySelector('[data-aq-note]'); if (x) { x.textContent = t; x.dataset.kind = k || ''; } };
      const save = () => { clearTimeout(timer); going = going.then(async () => { const now = JSON.stringify(S); if (now === saved || sent) return; note('Saving...'); let e = null; try { e = (await (one1 ? sb.rpc('agent_ask_save', { p_appraisal: o.id, p: S }) : sb.rpc('agent_ask_defaults_save', { p: S }))).error; } catch (x) { e = x; }
        if (e) { note('Not saved yet. ' + (H.netErr(e) ? 'There\'s no signal. It\'s tried again when you change something or have signal.' : said(e)), 'err'); return; } saved = now; if (one1 && !own) { own = true; follow(); } const n = flag(true); note(n ? `Saved ${H.now()}, but ${n === 1 ? 'one question needs' : n + ' questions need'} a look.` : 'Saved ' + H.now() + '.', n ? 'err' : ''); }); return going; };
      // what of a question wouldn't be kept, said beside it once it has been saved
      const flag = now => { let k = 0; S.qs.forEach(q => { const p = host.querySelector(`[data-aq="${q.key}"] [data-aq-bad]`), t = q.off || sent ? '' : A.lacks(q); if (!p) return; if (now ? t : t && bads.includes(q.key)) k++; if (now) bads = bads.filter(x => x !== q.key).concat(t ? q.key : []); p.textContent = bads.includes(q.key) ? t : ''; }); return k; };
      const soon = () => { clearTimeout(timer); timer = setTimeout(save, 900); };
      const follow = () => { const x = host.querySelector('[data-aq-follow]'); if (!x) return; x.innerHTML = sent ? 'This appraisal has been sent, so its questions stay as they are. An updated version can change them.' : own ? 'These are this home\'s own. <button type="button" class="btn link" data-aq-back>Go back to your default questions</button>' : `These follow ${H.plink('appraisals/questions', 'your default questions', 'btn link')} until you change something here.`; };
      const card = q => { const id = 'aq' + (++n), known = !!q.known || q.open, a = said0[q.key], custom = /^pri_c_/.test(q.key), ch = ['choice', 'many'].includes(q.type), G1 = of(q.gate).filter(x => !x.keep), at = G1.indexOf(q);
        return `<div class="aq-q${q.off ? ' off' : ''}" data-aq="${esc(q.key)}"><div class="aq-w">${q.gate === 'others' ? '' : `<textarea class="aq-lead" rows="1" maxlength="${A.LEN.lead}" data-lead aria-label="Lead-in" placeholder="So that I..." data-nodirty>${esc(q.lead)}</textarea>`}<textarea class="aq-text" rows="1" maxlength="${A.LEN.text}" data-words aria-label="Question" placeholder="Your question" data-nodirty>${esc(q.text)}</textarea></div>
          ${q.keep ? '' : `<label class="aps-show aq-on"><input type="checkbox" data-on data-nodirty${q.off ? '' : ' checked'}> Ask</label>`}
          ${q.keep || q.off || known ? '' : `<div class="apl-from aq-must" role="group" aria-label="Does it have to be answered?">${[['1', 'Required'], ['', 'Can be skipped']].map(([v, t]) => `<button type="button" class="apl-chip" data-must="${v}" aria-pressed="${q.must === !!v}">${t}</button>`).join('')}</div>${!q.must && A.leadsTo(S, q).length ? '<p class="small aq-how">If they skip this, the required ones it leads to aren\'t asked.</p>' : ''}`}
          ${custom ? `<div class="aq-own"><label class="f" for="${id}t">Answer</label><select id="${id}t" data-type data-nodirty>${A.TYPES.map(t => `<option value="${t}"${q.type === t ? ' selected' : ''}>${esc(A.TYPE_NAMES[t])}</option>`).join('')}</select></div>` : `<p class="small aq-how">${esc(HOW(q))}</p>`}
          ${ch && !q.locked ? `<details class="aq-ch"${custom ? ' open' : ''}><summary>${custom ? 'The choices' : 'Change the choices'}</summary><textarea rows="${Math.min(8, Math.max(3, q.choices.length))}" data-choices data-nodirty aria-label="The choices, one to a line">${esc(lines(q))}</textarea><p class="small">One to a line, at least two.${q.meets > 1 || q.counts !== 'none' ? ` The first ${q.meets === 1 ? 'one counts' : q.meets + ' count'} toward your triangle.` : ''}</p>${custom && q.type === 'choice' ? `<label class="aps-show"><input type="checkbox" data-other data-nodirty${q.other ? ' checked' : ''}> They can type their own</label>` : ''}</details>` : ''}
          ${one1 && !q.keep ? a ? `<p class="small aq-said">They've told you: <strong>${esc(q.key === 'pri_close' && G0.changed && a.choice === 'Not today' ? 'Yes, after first saying not today' : A.words(a))}</strong></p>` : q.off ? '' : `<label class="aps-show aq-know"><input type="checkbox" data-know data-nodirty${known ? ' checked' : ''}> I know this already</label>${known ? `<div class="aq-known">${q.type === 'choice' ? `<div class="apl-from" role="group" aria-label="What you know">${q.choices.map(c => `<button type="button" class="apl-chip" data-kpick="${esc(c.t)}" aria-pressed="${!!q.known && q.known.pick === c.t}">${esc(c.t)}</button>`).join('')}</div>` : ''}<input type="text" data-knote maxlength="${A.LEN.note}" autocomplete="off" data-nodirty aria-label="Your note" placeholder="${q.type === 'choice' ? 'A note, if you like' : 'What you know'}" value="${esc(q.known ? q.known.note : '')}"><p class="small">Only you see this. The question isn't asked.</p></div>` : ''}` : ''}
          <p class="small aq-bad" data-aq-bad role="status"></p>${custom ? `<div class="aq-acts">${at > 0 ? '<button type="button" class="btn link" data-move="-1">Move up</button>' : ''}${at < G1.length - 1 ? '<button type="button" class="btn link" data-move="1">Move down</button>' : ''}<button type="button" class="btn link" data-rm>Remove</button></div>` : ''}</div>`; };
      const draw = focus => { n = 0; host.innerHTML = `<div class="aq"><p class="small" data-aq-follow${one1 ? '' : ' hidden'}></p><fieldset${sent ? ' disabled' : ''}><legend>${one1 ? 'On this appraisal, the questions' : 'On a new appraisal, the questions'}</legend><div class="apl-from">${[['ask', 'Are asked'], ['none', 'Aren\'t asked at all']].map(([k, t]) => `<button type="button" class="apl-chip" data-mode="${k}" aria-pressed="${(S.mode === 'none') === (k === 'none')}">${t}</button>`).join('')}</div>
          <div data-aq-list${S.mode === 'none' ? ' hidden' : ''}>${V && V.basic && gates.length < 2 ? '<p class="small">This appraisal is one page, so questions go before the price only.</p>' : ''}<div class="aq-all" role="group" aria-label="Every question"><span>Every question</span><div class="apl-from">${[['1', 'Required'], ['', 'Can be skipped']].map(([v, t]) => `<button type="button" class="apl-chip" data-all="${v}" aria-pressed="${asked().length > 0 && asked().every(q => q.must === !!v)}">${t}</button>`).join('')}</div></div>${gates.map(g => `<section class="aq-gate" data-gate="${g}"><div class="aq-gh"><div><h3>${esc(HEAD[g])}</h3><p class="small">${g === 'others' ? 'A page of its own, after "Still one or two to go".' : `Pops up from "${esc(A.GATE[g].button)}".`}</p></div>${sent ? '' : H.pill(`data-add="${g}"`, 'Add a question ' + HEAD[g].charAt(0).toLowerCase() + HEAD[g].slice(1))}</div>${of(g).map(card).join('')}${g === 'others' ? '' : `<p><button type="button" class="btn link" data-try="${g}">See it as they would</button></p>`}</section>`).join('')}</div></fieldset><p class="small aq-note" data-aq-note role="status"></p></div>`; follow(); flag(); const f = focus && host.querySelector(focus); if (f) f.focus(); grow(); };
      const grow = () => host.querySelectorAll('.aq-lead, .aq-text').forEach(t => { t.style.height = 'auto'; if (t.scrollHeight) t.style.height = t.scrollHeight + 2 + 'px'; }), sel = k => `[data-aq="${k}"]`;
      host.onclick = async e => { const b = e.target.closest('button'); if (!b || !host.contains(b)) return; const d = b.dataset, c = b.closest('[data-aq]'), q = c && find(c.dataset.aq);
        if ('mode' in d) { S.mode = d.mode === 'none' ? 'none' : modeOf(); draw(`[data-mode="${d.mode}"]`); return save(); }
        if ('must' in d) { q.must = !!d.must; S.mode = modeOf(); draw(`${sel(q.key)} [data-must="${d.must}"]`); return save(); }
        // one tap for them all. When he has chosen question by question, it asks first
        if ('all' in d) { if (d.sure !== '1' && new Set(asked().map(x => x.must)).size > 1) { d.sure = '1'; b.textContent = 'Tap again to change them all'; return; } S.qs.forEach(x => { if (!x.keep && gates.includes(x.gate)) x.must = !!d.all; }); S.mode = modeOf(); draw(`[data-all="${d.all}"]`); return save(); }
        if ('add' in d) { if (S.qs.length >= A.MAX_QS) return note(`Up to ${A.MAX_QS} questions.`, 'err'); const q1 = { key: A.newKey(), gate: d.add, step: d.add === 'others' ? 2 : 0, lead: '', text: '', type: 'text', choices: [], other: false, off: false, counts: 'none', meets: 1, locked: false, tim: false, keep: false, when: '', must: asked().length > 0 && asked().every(x => x.must) }, L = of(d.add).filter(x => !x.keep), last = L[L.length - 1]; S.qs.splice(last ? S.qs.indexOf(last) + 1 : 0, 0, q1); return draw(`${sel(q1.key)} ${d.add === 'others' ? '[data-words]' : '[data-lead]'}`); }
        if ('move' in d) { const L = of(q.gate).filter(x => !x.keep), to = L[L.indexOf(q) + +d.move], i = S.qs.indexOf(q), j = S.qs.indexOf(to); S.qs[i] = to; S.qs[j] = q; draw(`${sel(q.key)} [data-move="${d.move}"]`); return save(); }
        if ('rm' in d) { if (d.sure !== '1') { d.sure = '1'; b.textContent = 'Tap again to remove it'; return; } S.qs.splice(S.qs.indexOf(q), 1); draw(`[data-gate="${q.gate}"] [data-add]`); return save(); }
        if ('kpick' in d) { const k = q.known || { pick: '', note: '' }; q.known = { pick: k.pick === d.kpick ? '' : d.kpick, note: k.note }; c.querySelectorAll('[data-kpick]').forEach(x => x.setAttribute('aria-pressed', String(x.dataset.kpick === q.known.pick))); tidy(q); return save(); }
        if ('aqBack' in d) { if (d.sure !== '1') { d.sure = '1'; b.textContent = 'Tap again: this home\'s own changes go'; return; } b.disabled = true; clearTimeout(timer); await going; const r = await sb.rpc('agent_ask_save', { p_appraisal: o.id, p: null }).then(x => x, x => ({ error: x })); if (!host.isConnected) return; if (r.error) { b.disabled = false; return note('Not changed. ' + (H.netErr(r.error) ? 'There\'s no signal.' : said(r.error)), 'err'); } S = A.clean(r.data); saved = JSON.stringify(S); own = false; draw(); return note('Back to your default questions.'); }
        if ('try' in d) return trial(d.try, b); };
      // something noted, or it isn't known: a tick with nothing beside it still asks the question
      const tidy = q => { if (q.known && !q.known.pick && !q.known.note) { delete q.known; q.open = true; } else delete q.open; };
      host.oninput = e => { const t = e.target, c = t.closest('[data-aq]'), q = c && find(c.dataset.aq), d = t.dataset; if (!q) return; if ('lead' in d) q.lead = one(t.value); else if ('words' in d) q.text = one(t.value); else if ('choices' in d) q.choices = fromLines(t.value, true); else if ('knote' in d) { q.known = { pick: (q.known || {}).pick || '', note: one(t.value) }; tidy(q); } else return; grow(); flag(); soon(); };
      host.onchange = e => { const t = e.target, c = t.closest('[data-aq]'), q = c && find(c.dataset.aq), d = t.dataset; if (!q) return; if ('on' in d) { q.off = !t.checked; draw(`${sel(q.key)} [data-on]`); } else if ('type' in d) { q.type = t.value; if (q.type !== 'choice') q.other = false; draw(`${sel(q.key)} [data-type]`); } else if ('other' in d) q.other = t.checked; else if ('know' in d) { if (t.checked) q.open = true; else { delete q.known; delete q.open; } draw(`${sel(q.key)} ${t.checked ? '[data-knote]' : '[data-know]'}`); } save(); };
      // the popup as they see it, keeping nothing
      const trial = (g, b) => { let h = $('#aqTry'); if (h) h.remove(); h = document.createElement('div'); h.id = 'aqTry'; h.hidden = true; h.innerHTML = '<article class="apv-doc" data-on="1"></article>'; host.appendChild(h); const face = A.face(Object.assign({}, S, { mode: S.mode === 'none' ? 'skip' : S.mode }), true), t = attach({ doc: h, mode: 'preview', read: async () => ({ face }), names: async () => ['The first owner', 'The second owner'] }); t.ask(g, b).then(k => { if (!k) note('Nothing is asked there as it stands.'); }); };
      draw(); const online = () => { if (!host.isConnected) return window.removeEventListener('online', online); save(); }; window.addEventListener('online', online);
      return { save };
    }
    async function page(id, back) {
      H.header(id ? 'Questions for this appraisal' : 'Default questions', '', 0); H.actions(false); document.body.classList.remove('apv-present');
      H.main().innerHTML = `<div class="view-pad" id="aqPage"><span class="agent-flag af-plain">Only you see this</span><h1>${id ? 'Questions for this appraisal' : 'Your default questions'}</h1><p class="lede">${id ? 'If you know an answer already, tick it and note it here. That question is never asked.' : 'Each pops up from the button to the next page of an appraisal. Every new appraisal starts with these, and you can change them for one home.'}</p><div id="aqHost"></div><div class="toolbar">${back ? H.plink(back, 'Done', 'btn primary') : id ? H.plink(`appraisals/${id}`, 'Open the appraisal', 'btn ghost') : H.plink('appraisals', 'All appraisals', 'btn ghost')}</div></div>`;
      H.top(); await editor($('#aqHost'), id ? { id } : {});
    }
    return { attach, editor, sends, unsent, clear, defaults: () => page(), set: (id, back) => page(id, back) };
  };
})();
