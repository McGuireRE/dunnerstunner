// The marketing list, open, with the packages as buttons that tick it for you (Tim, 1:45pm 1 January 2027: "the default marketing package view to be
// the custom panel, open. the options of a package ... should be available as buttons that apply a template of selections"). One list for every screen:
// the sellers' page two (look 21), presenting, "The marketing they chose", the appraisal's set-up, Your campaign and the agreement's Discussion page.
// The rules and the money are plan-core.js's (APL), the items and prices catalogue.js's.
//   const PK = window.PACKUI(H)
//     .list(E)        E: { host, plan, packs (the packages offered), book (the price list a package is ticked from), line (said beside the buttons), rec (what
//                     Tim recommends, when it isn't a whole package), prep (work from "Before you sell"), pics, quotes (Tim's: a box for each price still to
//                     come), tim (his screens: says when a list holds older prices), bands, extras, clear, ro, price(plan), note(plan, price), foot (html under
//                     the total), changed(plan, done) }; answers { set(plan), plan() }
//     .camp(box, camp, o)   the same list over a campaign's own shape (Your campaign, an agreement): o: { compute, lim, changed, tim, own, setOwn (an agreement
//                     keeps who supplies the LIM in its costs on signing, not in the campaign: read from there, and told of a change) }
//     .why(plan, price)     where the total comes from, in a line
(function () {
  window.PACKUI = function (H) {
    const A = window.APL, { esc } = H, cash = n => '$' + Number(n).toLocaleString('en-NZ', Math.round(n) === n ? {} : { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    const plural = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`, asks = p => p.ask ? `, plus ${plural(p.ask, 'quote')}` : '', name = k => PACKAGES[k].name;
    const SHORT = { rc_bronze: 'Bronze', rc_silver: 'Silver', rc_gold: 'Gold', rc_plat: 'Platinum', m_launch: 'Photos', m_pv: 'Photos and video', m_full: 'Plus social video', s1: '1 week', s2: '2 weeks', s3: '3 weeks', tm_lo: 'Up to $400,000', tm_mid: 'To $1 million', tm_hi: 'Over $1 million' };
    const SECS = { Featured: 'Video and television', 'realestate.co.nz upgrades': 'realestate.co.nz upgrade', 'Trade Me': 'Trade Me' };
    const why = (plan, p) => !PACKAGES[plan.base] ? '' : p.saving > 0 ? A.whole(plan) ? `Includes the ${name(plan.base)} package's saving of ${cash(p.saving)}.` : `Held at the ${name(plan.base)} package's price, plus anything added.` : p.items > 0 && !A.whole(plan) ? `Each item at its own price, which comes to less than ${name(plan.base)}.` : '';
    // how far the page's own bars reach over the list, so the buttons and the total sit clear of them (a menu down the side isn't one)
    function bars(el) {
      let r = el.parentElement; while (r && r !== document.body && !/auto|scroll/.test(getComputedStyle(r).overflowY)) r = r.parentElement;
      // a fixed bar is measured where it stands (the menu is at the foot on a phone and along the top on a computer); a sticky one by where it will stop
      const at = (q, side) => Math.max(0, ...[...(r || document).querySelectorAll(q)].map(x => { const c = getComputedStyle(x), b = x.getBoundingClientRect(); if (!/sticky|fixed/.test(c.position) || !x.getClientRects().length || b.height >= innerHeight / 2) return 0;
        if (c.position === 'sticky') return b.height + (parseFloat(c[side]) || 0); return side === 'top' ? b.top < innerHeight / 2 ? b.bottom : 0 : b.top > innerHeight / 2 ? innerHeight - b.top : 0; }));
      el.style.setProperty('--pk-top', at('header.top, .p-up-row, .apv-top, .bd-top, .cp-over-top', 'top') + 'px'); el.style.setProperty('--pk-bot', at('.actions, .pnav', 'bottom') + 'px');
    }

    function list(E) {
      let pics = {}, undo = null, only = false; const refused = Object.assign({}, E.refused), ro = !!E.ro, eff = p => E.hold ? Object.assign({}, p, { book: A.held(p, A.bookOf(p)) }) : p, price = E.price || (p => A.price(eff(p))), sel = () => E.plan.sel, on = id => !!sel()[id], book = () => A.bookOf(eff(E.plan)), fromBook = E.book || A.now();
      // hold: a list not sent yet keeps its earlier prices only while they cost less, as what is written from it does
      const bare = p => Object.assign({}, p, { prep: [] }), pure = p => A.pure(bare(p)), quoted = k => (E.plan.quoted || {})[k];
      E.host.innerHTML = `<div class="pk"><div class="pk-top" data-pk="top"></div><p class="small pk-old" data-pk="old" hidden></p><div id="aplList" data-pk="list"></div><div class="apl-tot" data-pk="foot"><div id="aplTot" role="status"></div>${E.foot || ''}</div></div>`;
      const at = k => E.host.querySelector(`[data-pk="${k}"]`), drawn = {}, put = (k, h) => { if (drawn[k] !== h) { at(k).innerHTML = h; drawn[k] = h; } };
      const picBtn = id => { const k = A.PIC_OF[id]; return k && pics[k] ? `<button type="button" class="apl-pic" data-pic="${esc(k)}" aria-label="See an example: ${esc(A.PICS.find(x => x[0] === k)[1])}"><img src="${esc(pics[k])}" alt=""></button>` : ''; };
      const quoteBox = k => E.quotes ? `<label class="apl-q"><span>${k in refused ? 'One amount, please, such as 450' : 'Quote, incl. GST'}</span><input type="text" inputmode="decimal" data-nodirty data-quote="${esc(k)}" maxlength="10" value="${esc(k in refused ? refused[k] : quoted(k) || '')}"${k in refused ? ' aria-invalid="true"' : ''} placeholder="$"></label>` : '';
      const words = (t, d, p) => `<span class="apl-w"><span class="apl-t">${esc(t)}</span>${d ? `<span class="small">${esc(d)}</span>` : ''}</span>${p == null ? '' : `<span class="apl-p">${esc(p)}</span>`}`;
      // who supplies the LIM: asked, never just ticked off
      const limRow = i => { const own = A.limOwn(E.plan), b = (k, t, p) => ro && own !== (k === 'own') ? '' : `<button type="button" data-lim="${k}" aria-pressed="${own === (k === 'own')}"${ro ? ' disabled' : ''}>${t}<small>${esc(cash(p))}</small></button>`;
        return `<li class="pk-one" data-item="lim"><span class="apl-t">${esc(i.name)}</span><div class="pk-chips" role="group" aria-label="${esc(i.name)}">${b('tim', 'Tim orders it', A.unit('lim', sel(), book()))}${b('own', E.tim ? 'They\'ll supply it' : 'I\'ll supply it', 0)}</div></li>`; };
      function row(i) {
        if (i.id === 'lim') return limRow(i);
        const n = sel()[i.id] || 0; if ((only || ro) && !n) return '';
        if (i.qty) return `<li class="apl-row${n ? ' on' : ''}" data-item="${esc(i.id)}"><div class="apl-l">${words(i.name, cash(A.unit(i.id, sel(), book())) + ' each')}</div>${picBtn(i.id)}<div class="apl-qty"><button type="button" data-step="-1" aria-label="One fewer: ${esc(i.name)}"${ro || !n ? ' disabled' : ''}>−</button><span role="status" aria-label="${esc(plural(n, i.unit[0]))}">${n}</span><button type="button" data-step="1" aria-label="One more: ${esc(i.name)}"${ro || n >= i.max ? ' disabled' : ''}>+</button></div></li>`;
        const off = !A.open(sel(), i.id), d = off ? on('rc_plat') ? 'Platinum already includes it' : 'Goes with Bronze, Silver or Gold' : i.group === 'trademe' ? '' : i.desc || '';
        return `<li class="apl-row${n ? ' on' : ''}" data-item="${esc(i.id)}"><label class="apl-l"><input type="checkbox" data-nodirty data-tick="${esc(i.id)}"${n ? ' checked' : ''}${ro || off ? ' disabled' : ''}>${words(i.name, d, i.poa ? quoted(i.id) ? cash(quoted(i.id)) : 'Quote' : off ? '' : cash(A.unit(i.id, sel(), book())))}</label>${picBtn(i.id)}${i.poa && n ? quoteBox(i.id) : ''}</li>`;
      }
      // an either-or group as a row of buttons
      function one(L) {
        const g = L[0].group, i = L.find(x => on(x.id)); if ((only || ro) && !i) return ''; const show = ro ? [i] : [null, ...L];
        return `<li class="pk-one" data-group="${g}"><div class="pk-chips" role="group" aria-label="${esc(L[0].sec)}">${show.map(x => `<button type="button" data-one="${g}" data-pick="${x ? x.id : ''}" aria-pressed="${x ? on(x.id) : !i}"${ro ? ' disabled' : ''}>${x ? `${esc(SHORT[x.id])}<small>${esc(cash(A.unit(x.id, sel(), book())))}</small>` : 'None'}</button>`).join('')}</div>${i ? `<div class="pk-desc">${i.desc && g !== 'trademe' ? `<span class="small">${esc(i.desc)}</span>` : ''}${picBtn(i.id)}</div>` : ''}</li>`;
      }
      const head = (t, n) => `<h4 class="pk-g"><span>${esc(t)}</span>${n && !ro ? `<span class="small">${n} ticked</span>` : ''}</h4>`;
      const band = () => Object.keys(sel()).find(k => /^tm_/.test(k)) || E.plan.band;
      function secs() {
        const L = CATALOGUE.slice(1).map(s => { const g = s.items.filter(i => i.group && (i.group !== 'trademe' || E.bands)), rest = s.items.filter(i => !g.includes(i) && (i.group !== 'trademe' || i.id === band())), b = (g.length ? one(g) : '') + rest.map(row).join('');
          return b ? `<section>${head(SECS[s.sec] || s.sec, s.items.filter(i => on(i.id)).length)}<ul class="apl-rows">${b}</ul></section>` : ''; });
        const P = E.plan.prep || [], W = (E.prep || []).map((w, i) => { const t = P.includes(w); return (only || ro) && !t ? '' : `<li class="apl-row${t ? ' on' : ''}" data-prep="${i}"><label class="apl-l"><input type="checkbox" data-nodirty data-work="${i}"${t ? ' checked' : ''}${ro ? ' disabled' : ''}>${words(w, '', quoted(w) ? cash(quoted(w)) : 'Quote')}</label>${t ? quoteBox(w) : ''}</li>`; }).join('');
        if (W) L.push(`<section>${head('Getting the home ready', P.length)}<ul class="apl-rows">${W}</ul></section>`);
        if (E.extras) { const X = E.plan.extras || []; L.push(`<section>${head('Other items', 0)}<p class="small">Any supplier or service, at a price you type.</p>${X.map((x, n) => `<div class="pk-x"><input type="text" placeholder="Item" aria-label="Item" value="${esc(x.name)}" data-xname="${n}"><input type="text" inputmode="decimal" placeholder="$" aria-label="Price" value="${esc(x.price)}" data-xprice="${n}"><button type="button" class="btn link" data-rmx="${n}" aria-label="Remove">✕</button></div>`).join('')}${H.pill('id="cbAddX"', 'Add an item')}</section>`,
          `<section>${head('Agreed campaign total', 0)}<label class="small" for="cbOverride">If you've agreed one price, type it here and it's used instead. Optional.</label><input type="text" id="cbOverride" inputmode="decimal" value="${esc(E.plan.override || '')}" placeholder="$"></section>`); }
        return L.join('') + `<details class="apl-sec"${E.allOpen ? ' open' : ''} data-always><summary><span>Always included, no charge</span></summary><ul class="apl-list">${CATALOGUE[0].items.map(i => `<li>${esc(i.name)}</li>`).join('')}</ul></details>`;
      }
      function top() {
        const k0 = E.plan.base, mixed = !pure(E.plan) || !!String(E.plan.override || '').trim(), own = A.limOwn(E.plan), away = E.rec && JSON.stringify(Object.entries(A.withLim(E.rec, own).sel).sort()) !== JSON.stringify(Object.entries(sel()).sort());
        const btn = (d, t, x) => `<button type="button" class="pk-l" ${d}${x || ''}>${t}</button>`;
        return `${E.packs.length ? `<div class="pk-packs" role="group" aria-label="Packages">${E.packs.map(k => { const me = k === k0; return `<button type="button" data-pkg="${k}" aria-pressed="${me && !mixed}"${me && mixed ? ' class="mix"' : ''}>${esc(name(k))}<small>${me && mixed ? 'changed' : esc(cash(A.packTotal(k, band(), me ? book() : fromBook, own)))}</small></button>`; }).join('')}</div>` : ''}
          ${ro ? '' : `<div class="pk-un"><span role="status">${undo ? `${esc(undo.say)} ${btn('data-undo', 'Undo')}` : away ? btn('data-rec', 'Back to what Tim recommends') : esc(E.line || '')}</span>${E.clear ? btn('data-pkg=""', 'Clear') : ''}${btn('data-only', only ? 'Show everything' : 'Show only ticked', ` aria-pressed="${only}"`)}</div>`}`;
      }
      function foot() {
        const p = price(E.plan), n = E.note ? E.note(E.plan, p) : why(eff(E.plan), p); E.host.querySelector('#aplTot').innerHTML = p.none ? `<span>${esc(p.none)}</span>` : `<strong class="apl-n">${esc(cash(p.total))}</strong> <span>${p.over ? 'agreed, ' : ''}incl. GST${asks(p)}</span>${n ? `<span class="small">${esc(n)}</span>` : ''}`;
        const t = E.tim && !ro && book() < A.now() ? price(A.today(E.plan)) : null, o = at('old'); o.hidden = !t || t.total === p.total;
        const h = o.hidden ? '' : `Kept at the prices it was chosen at. At today's prices it would be ${esc(cash(t.total))}. <button type="button" class="pk-l" data-today>Use today's prices</button>`; put('old', h);
      }
      function draw(focus) { const a = at('list').querySelector('[data-always]'); if (a) E.allOpen = a.open; put('top', top()); put('list', secs()); foot(); bars(E.host.firstElementChild);
        if (focus) { const f = E.host.querySelector(focus); if (f && !f.disabled) f.focus({ preventScroll: true }); } }
      const go = (p, focus, keep) => { if (!keep) undo = null; E.plan = p; draw(focus); E.changed(p, true); }, soft = p => { E.plan = p; if (undo) { undo = null; put('top', top()); } foot(); E.changed(p, false); };   // typed since: an Undo would take that off too, so it goes
      // a package: its ticks go on in place of what was there. Who supplies the LIM, items he typed in and work from "Before you sell" stay, with their prices
      function pack(k) {
        const P = E.plan, was = P, over = String(P.override || '').trim(), mine = P.base ? !pure(P) : Object.keys(P.sel).length > 1, again = k && k === P.base && !mine && !over;
        const q = Object.fromEntries(Object.entries(P.quoted || {}).filter(([x]) => (P.prep || []).includes(x))), next = Object.assign({}, P, A.start(k, P.band, fromBook, A.limOwn(P)), { prep: P.prep || [], quoted: q }, E.extras ? { override: '' } : {}); Object.keys(refused).forEach(x => { if (!(P.prep || []).includes(x)) delete refused[x]; });
        // whatever it takes the place of can be had back in a tap, and at the prices it was at. The same package again, at the same price, changes nothing
        undo = (again ? price(next).total !== price(P).total : P.base || mine || over) ? { plan: was, say: !k ? 'Everything came off.' : again ? 'Now at today\'s prices.' : `${name(k)} ticked.${mine || over ? ' Your changes came off.' : ''}` } : null; go(next, `[data-pkg="${k}"]`, true);
      }
      E.host.onclick = e => {
        const t = e.target.closest('button'); if (!t) return; const d = t.dataset;
        if (d.pic) { const n = A.PICS.find(x => x[0] === d.pic)[1]; return H.look({ items: [{ src: pics[d.pic], alt: n, caption: `${n}: an example, not your home` }], label: 'An example', opener: t }); }
        if ('pkg' in d) { if (ro) { E.plan = A.start(d.pkg, E.plan.band, fromBook, A.limOwn(E.plan)); return draw(`[data-pkg="${d.pkg}"]`); } return pack(d.pkg); }
        if (ro) return;
        if ('undo' in d) { const p = undo.plan; return go(p, `[data-pkg="${p.base || ''}"]`); }
        if ('only' in d) { only = !only; return draw('[data-only]'); }
        if (d.lim) return go(A.withLim(E.plan, d.lim === 'own'), `[data-lim="${d.lim}"]`);
        if ('rec' in d) return go(Object.assign({}, E.plan, A.withLim(E.rec, A.limOwn(E.plan)), { prep: E.plan.prep || [], quoted: E.plan.quoted }), '[data-only]');
        if ('today' in d) { undo = { plan: E.plan, say: 'Now at today\'s prices.' }; return go(A.today(E.plan), '[data-only]', true); }
        if (d.one) { let p = E.plan; if (d.pick) p = A.set(p, d.pick, 1); else { const x = Object.keys(p.sel).find(k => (ITEMS[k] || {}).group === d.one); if (x) p = A.set(p, x, 0); } return go(d.one === 'trademe' && d.pick ? Object.assign({}, p, { band: d.pick }) : p, `[data-one="${d.one}"][data-pick="${d.pick}"]`); }
        if (d.step) { const id = t.closest('[data-item]').dataset.item, n = (sel()[id] || 0) + +d.step; return go(A.set(E.plan, id, n), `[data-item="${id}"] [data-step="${n ? d.step : 1}"]`); }
        if (d.rmx) { const X = E.plan.extras.slice(); X.splice(+d.rmx, 1); return go(Object.assign({}, E.plan, { extras: X }), '#cbAddX'); }
        if (t.id === 'cbAddX') { const X = (E.plan.extras || []).concat({ name: '', price: '' }); return go(Object.assign({}, E.plan, { extras: X }), `[data-xname="${X.length - 1}"]`); }
      };
      E.host.onchange = e => {
        const t = e.target, d = t.dataset; if (ro) return;
        if (d.tick) return go(A.set(E.plan, d.tick, t.checked ? 1 : 0), `[data-tick="${d.tick}"]`);
        if (d.work) { const w = E.prep[+d.work], L = (E.plan.prep || []).filter(x => x !== w); return go(Object.assign({}, E.plan, { prep: t.checked ? E.prep.filter(x => x === w || L.includes(x)) : L }), `[data-work="${d.work}"]`); }
        // typed: its own row only, in place. Drawn again, the tick or box he is on his way to would be lost. "450 to 500" isn't an amount: it stays, and says so
        if (d.quote) { const k = d.quote, g = quoted(k), li = t.closest('li'), bad = !!t.value.trim() && !g; if (bad) refused[k] = t.value; else delete refused[k];
          li.querySelector('.apl-p').textContent = g ? cash(g) : 'Quote'; t.closest('.apl-q').querySelector('span').textContent = bad ? 'One amount, please, such as 450' : 'Quote, incl. GST'; if (!bad) t.value = g || ''; t[bad ? 'setAttribute' : 'removeAttribute']('aria-invalid', 'true'); delete drawn.list; E.changed(E.plan, true); return; }
        if (t.id === 'cbOverride' || d.xname || d.xprice) { typed(t); put('top', top()); delete drawn.list; E.changed(E.plan, true); }
      };
      function typed(t) { const d = t.dataset, v = t.value.trim(); if (t.id === 'cbOverride') return soft(Object.assign({}, E.plan, { override: v })); const n = +(d.xname || d.xprice); soft(Object.assign({}, E.plan, { extras: E.plan.extras.map((x, i) => i === n ? Object.assign({}, x, { [d.xname ? 'name' : 'price']: v }) : x) })); }
      E.host.oninput = e => { const t = e.target, d = t.dataset; if (ro) return; if (t.id === 'cbOverride' || d.xname || d.xprice) return typed(t); if (!d.quote) return;
        const n = Math.round(A.amount(t.value) * 100) / 100, q = Object.assign({}, E.plan.quoted); if (n > 0 && n <= 1000000) { q[d.quote] = n; delete refused[d.quote]; } else delete q[d.quote]; soft(Object.assign({}, E.plan, { quoted: q })); };
      // the page's bars can change height after the list is drawn, so they are measured again as it scrolls, for as long as it is there
      draw(); const el = E.host.firstElementChild; let due = 0; const again = () => { if (!el.isConnected) return removeEventListener('scroll', again, true); if (!due) due = requestAnimationFrame(() => { due = 0; if (el.isConnected) bars(el); }); }; addEventListener('scroll', again, { capture: true, passive: true }); requestAnimationFrame(() => { if (el.isConnected) bars(el); });
      Promise.resolve(E.pics ? E.pics() : {}).then(x => { if (!E.host.isConnected || !x || !Object.keys(x).length) return; pics = x; draw(); }, () => { });
      return { set: p => { Object.keys(refused).forEach(k => { delete refused[k]; }); go(p); }, plan: () => E.plan };
    }

    // a campaign as Your campaign and an agreement keep it: { pkg, band, items, extras, quoted, override, book }. Its total leaves the LIM out, which is charged on its
    // own line; the list shows both. One with no book was chosen before 1 January 2027 and is still added up as it was then (compute), until he changes its package
    function camp(box, camp, o) {
      const clone = x => JSON.parse(JSON.stringify(x)), odd = {}, q = {}; Object.entries(camp.quoted || {}).forEach(([k, v]) => { const n = A.amount(v); if (n > 0) q[k] = n; else if (String(v || '').trim()) odd[k] = String(v); });
      const plan = Object.assign({ base: camp.pkg || null, band: camp.band || 'tm_mid', sel: A.withLim({ sel: camp.items || {} }, o.own ? o.own() : A.limOwn({ sel: camp.items })).sel, prep: [], quoted: q, extras: clone(camp.extras || []), override: camp.override || '' }, camp.book ? { book: camp.book } : {});
      const as = p => { const items = Object.assign({}, p.sel), quoted = Object.assign({}, odd, Object.fromEntries(Object.entries(p.quoted || {}).map(([k, v]) => [k, String(v)]))); delete items.lim; if (o.own) delete items.lim_own; Object.keys(quoted).forEach(k => { if (!items[k]) delete quoted[k]; });
        return Object.assign({ pkg: p.base || null, band: p.band, items, extras: p.extras || [], quoted, override: p.override || '' }, p.book ? { book: p.book } : {}); };
      const price = p => { const c = o.compute(as(p)), r = n => Math.round(n * 100) / 100, lim = A.limOwn(p) ? 0 : o.lim; return !c.lines.length ? { total: 0, items: 0, saving: 0, ask: 0, none: 'Nothing chosen yet.' } : { total: c.overridden ? c.total : r(c.total + lim), items: r(c.itemsTotal + lim), saving: c.saving, ask: c.lines.filter(l => l.poa).length, over: c.overridden, line: c.total }; };
      return list({ host: box, plan, packs: Object.keys(PACKAGES), quotes: true, tim: o.tim !== false, bands: true, extras: true, clear: true, refused: odd, price,
        note: (p, x) => x.over ? `The items come to ${cash(x.items)}${A.limOwn(p) ? '' : ', with the LIM'}.` : `${why(p, x)}${A.limOwn(p) ? '' : ` Without the LIM, the marketing line is ${cash(x.line)}.`}`.trim(),
        changed: (p, done) => { const n = clone(as(p)); if (!n.book) delete camp.book; Object.keys(odd).forEach(k => { if ((p.quoted || {})[k]) delete odd[k]; }); Object.assign(camp, n); if (o.setOwn) o.setOwn(A.limOwn(p)); if (done && o.changed) o.changed(); } });
    }
    return { list, camp, why, cash };
  };
})();
