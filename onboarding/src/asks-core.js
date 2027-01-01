// The questions between an appraisal's pages (128; Tim, 31 December 2026: "any questions are intended to popup and be a gate/wall for the subsequent
// page"). Rules and words only: no page and no database. A set is his: the defaults he prepares, then each appraisal's own copy. Migration 128 holds the
// same rules (ask_std, ask_set, ask_face, ask_answer), and tests/asks-local.js compares the two.
//   a set: { v, mode, qs: [{ key, gate, step, lead, text, type, choices: [{ t, d }], other, off, known: { pick, note }, ... }] }
//     mode   none (nothing is asked), or must or skip: what a question without its own must takes, and what a page from before 134 goes by
//     must   on each question but the two always asked: true, it is answered before the next page; false, it can be skipped (134)
//     gate   the button it pops up from: price, campaign or fee; or others, the separate page for sellers still seeing other agents (step 0 to 2)
//     type   text, choice, many, date, money, and who (the owners who are here)
//     known  he knows it already, so it is never asked. His alone, with counts and meets: none of the three is in what a seller is given (face)
//   an answer: { q (the wording they saw), type, text, choice, choices, date, amount }. choice is always words, so everything that reads answers can read these
(function (root) {
  'use strict';
  const one = v => typeof v === 'string' ? v.replace(/\s+/g, ' ').trim() : '', isObj = v => !!v && typeof v === 'object' && !Array.isArray(v);
  const MODES = [['must', 'Must be answered'], ['skip', 'Can be skipped'], ['none', 'Not asked at all']], GATES = ['price', 'campaign', 'fee', 'others'], TYPES = ['text', 'choice', 'many', 'date', 'money'];
  const TYPE_NAMES = { text: 'Typed answer', choice: 'Tap one', many: 'Tick any', date: 'A date', money: 'A dollar figure' };
  const LEN = { lead: 200, text: 300, choice: 80, about: 200, note: 300, answer: 2000 }, MAX_QS = 40, MIN_CH = 2, MAX_CH = 12, MAX_AMOUNT = 100000000;
  // the button each gate is on, the popup's heading, and the page it opens
  const GATE = { price: { button: 'See price estimate', head: 'Before we get to price', page: 'price' }, campaign: { button: 'Customising Your Campaign', head: 'Exactly what you want', page: '2' },
    fee: { button: 'I\'m ready to go through the agreement', head: 'Where you\'re at', page: '3' }, others: { button: 'Still seeing other agents', head: '', page: 'others' } };
  const STEPS = [['What you\'ve heard so far', 'So that I can build on it, and not repeat it.'], ['What you made of it', 'So that your campaign has the parts you liked, and the parts that were missed.'], ['What feels right to you', 'So that we can work out something fair to both of us.']];
  const STILL = 'Still one or two to go', NO_DATE = 'No particular date', NOT_SURE = 'Not sure yet';
  const QUOTE = 'I\'ll prepare a quote for you, based on what you\'ve told me.', READY = 'Actually, I\'m comfortable listing my property today';
  const c = (...a) => a.map(x => Array.isArray(x) ? { t: x[0], d: x[1] } : { t: x, d: '' });
  // locked: its choices decide what comes next, so only its words can be changed. tim: asked only while he presents. keep: always asked, and never saved as
  // an answer: they decide whether the fee page opens. meets: how many of its first choices meet that corner of his triangle
  const STANDARD = () => [
    { key: 'pri_goal', gate: 'price', lead: 'So that I can shape everything around what matters to you...', text: 'what\'s your main goal in selling?', type: 'choice', choices: c('Settling an estate', 'Upsizing', 'Downsizing', 'Relocating for work', 'Relocating for lifestyle', 'Reducing debt', 'Realising an investment'), other: true, counts: 'motivation', meets: 7 },
    { key: 'pri_hand', gate: 'price', lead: 'I\'ll get the most the market has to offer, but to ensure I understand your situation...', text: 'how much do you need in the hand for your next step to work?', type: 'money', counts: 'price' },
    { key: 'pri_cover', gate: 'price', lead: 'So that we\'re working to the right figure...', text: 'what does that money need to cover?', type: 'many', choices: c('Repaying the mortgage', 'The next home', 'Other debts', 'Shares for family or an estate', 'Moving and settling in', 'Money left over to enjoy') },
    { key: 'pri_close', gate: 'price', lead: 'If we could design a campaign that fits your plans now...', text: 'are you comfortable signing an agreement to list today?', type: 'choice', choices: c('Yes', 'Not today'), locked: true, tim: true },
    { key: 'pri_by', gate: 'campaign', lead: 'So that I can customise the campaign to fit your plans...', text: 'when do you need to have your property sold by?', type: 'choice', choices: c('As soon as possible', 'Within three months', 'Three to six months', 'Later than that', 'No set time'), counts: 'time', meets: 2 },
    { key: 'pri_date', gate: 'campaign', lead: 'So that nothing catches you out along the way...', text: 'is there a date you\'re working toward, and what happens if it passes?', type: 'date', counts: 'time' },
    { key: 'pri_urge', gate: 'campaign', lead: 'So that I can set the right pace, and understand exactly what you want...', text: 'which of these sounds most like you?', type: 'choice', choices: c(['It has to be sold', 'The decision is out of my hands, and there\'s a deadline I can\'t move.'], ['I have to sell', 'Something has changed, like a job in another city or a separation.'],
      ['I need to sell', 'The property no longer suits. It\'s too much to look after, the stairs are getting harder, I don\'t feel settled here, or there\'s an estate to finalise.'], ['I want to sell', 'There\'s something better for us, like more room or being closer to the beach.'], ['I feel like selling', 'I\'m ready for a change of area, or just a change.'], ['I\'m open to selling', 'If the right buyer came along with the right price.']), counts: 'motivation', meets: 3 },
    { key: 'pri_under', gate: 'campaign', lead: 'So that I know how to guide you when offers come in...', text: 'if the best offer was a little under what you\'d hoped, what would you most likely do?', type: 'choice', choices: c('Take it, if it still gets me to my next step', 'Talk it through before deciding', 'Wait for another buyer', 'Stay where I am'), counts: 'price', meets: 2 },
    { key: 'pri_start', gate: 'campaign', lead: 'So that we start in the right place...', text: 'what would you rather see in the first two weeks?', type: 'choice', choices: c('Several buyers competing for it', 'A higher price, and time to wait for one buyer'), off: true },
    { key: 'pri_spoke', gate: 'fee', lead: 'So that I don\'t go over what you\'ve already covered...', text: 'have you spoken to any other agents?', type: 'choice', choices: c('Yes', 'No'), locked: true },
    { key: 'pri_met_all', gate: 'fee', lead: 'So that you have everything you need to compare...', text: 'have you had appraisals from all the agents you intend to?', type: 'choice', choices: c('Yes', STILL), locked: true, when: 'pri_spoke' },
    { key: 'pri_preferred', gate: 'fee', lead: 'So that I understand what matters to you in an agent...', text: 'if all agents charged the same, who would be your pick?', type: 'text', when: 'pri_spoke' },
    { key: 'pri_o_price', gate: 'others', step: 0, text: 'What price range have the other agents given you?', type: 'text' },
    { key: 'pri_o_marketing', gate: 'others', step: 0, text: 'What have they quoted for marketing?', type: 'text' },
    { key: 'pri_o_campaign', gate: 'others', step: 0, text: 'What sort of campaign did they suggest?', type: 'many', choices: c('Deadline sale', 'Auction', 'Negotiation', 'A set price', 'Tender', 'They didn\'t say') },
    { key: 'pri_o_thought', gate: 'others', step: 1, text: 'What did you think of what they offered?', type: 'text' },
    { key: 'pri_o_liked', gate: 'others', step: 1, text: 'Which of their suggestions did you like?', type: 'text' },
    { key: 'pri_o_missed', gate: 'others', step: 1, text: 'Is there anything you feel hasn\'t been covered?', type: 'text' },
    { key: 'pri_o_fair', gate: 'others', step: 2, text: 'What do you think is a fair fee?', type: 'text' },
    { key: 'pri_o_cheap', gate: 'others', step: 2, text: 'What would seem too cheap to do the job properly?', type: 'text' },
    { key: 'pri_o_decide', gate: 'others', step: 2, text: 'When do you plan to decide?', type: 'choice', choices: c('Today', 'This week', 'In the next two weeks', 'Not sure yet') },
    { key: 'pri_o_sign', gate: 'others', step: 2, text: 'If we could agree on a fair fee, are you comfortable signing an agreement to list today?', type: 'choice', choices: c('Yes', 'Not today'), locked: true, tim: true },
    { key: 'pri_here', gate: 'fee', lead: 'So that everyone hears the same thing...', text: 'who\'s here today?', type: 'who', keep: true, link: { lead: 'So that everyone hears the same thing...', text: 'who\'s deciding, and can they all be there?' } },
    { key: 'pri_sign', gate: 'fee', lead: 'So that we can plan the rest of today...', text: 'if it all looks right, are you ready to sign with Tim today?', type: 'choice', choices: c('Yes', 'Not yet'), locked: true, keep: true, link: { lead: 'So that we can plan the day...', text: 'if it all looks right, are you ready to sign with Tim that day?' } },
  ].map(q => Object.assign({ step: 0, lead: '', choices: [], other: false, off: false, counts: 'none', meets: 1, locked: false, tim: false, keep: false, when: '' }, q));
  const KEY_RE = /^pri_c_[a-z0-9]{6,12}$/, newKey = () => 'pri_c_' + (Date.now().toString(36) + Math.random().toString(36).slice(2)).replace(/[^a-z0-9]/g, '').slice(-10).padStart(8, 'x');

  // the cleaning rule (the database's ask_set). A question of his own with no wording is left out; one of the standard ones with a blank goes back to its
  // standard words. The standard ones never go: one that is missing comes back switched off. who's here and ready to sign are always there, and last
  function clean(p0) {
    const p = isObj(p0) ? p0 : {}, std = STANDARD(), o = { v: 1, mode: MODES.some(m => m[0] === p.mode) ? p.mode : 'skip', qs: [] }, all = o.mode === 'must';
    if (!Array.isArray(p.qs)) { o.qs = std.map(s => s.keep ? s : Object.assign(s, { must: all })); return o; }
    const seen = [], out = [];
    for (const q of p.qs) {
      if (out.length >= MAX_QS) break; if (!isObj(q) || typeof q.key !== 'string' || seen.includes(q.key)) continue;
      const s = std.find(x => x.key === q.key); if (!s && !(KEY_RE.test(q.key) && GATES.includes(q.gate))) continue;
      const lead = one(q.lead), text = one(q.text), fit = text && text.length <= LEN.text; if (!s && !fit) continue;
      const n = s ? Object.assign({}, s) : { key: q.key, gate: q.gate, step: q.gate === 'others' ? [0, 1, 2].includes(q.step) ? q.step : 2 : 0, lead: '', text: '', type: TYPES.includes(q.type) ? q.type : 'text', choices: [], other: false, off: false, counts: 'none', meets: 1, locked: false, tim: false, keep: false, when: '' };
      if (lead && lead.length <= LEN.lead) n.lead = lead; if (fit) n.text = text;
      if (['choice', 'many'].includes(n.type) && !n.locked) {
        const L = []; (Array.isArray(q.choices) ? q.choices : []).forEach(x => { const t = one(isObj(x) ? x.t : x), d = one(isObj(x) ? x.d : ''); if (t && t.length <= LEN.choice && L.length < MAX_CH && !L.some(y => y.t === t)) L.push({ t, d: d.length <= LEN.about ? d : '' }); });
        if (L.length >= MIN_CH) n.choices = L; else if (!s) n.type = 'text';
      }
      if (!s) n.other = n.type === 'choice' && q.other === true;
      if (!n.keep) { n.off = q.off === true; n.must = typeof q.must === 'boolean' ? q.must : all;
        const k = isObj(q.known) ? q.known : {}, pick = n.type === 'choice' && n.choices.some(x => x.t === k.pick) ? k.pick : '', note = one(k.note); if (pick || (note && note.length <= LEN.note)) n.known = { pick, note: note.length <= LEN.note ? note : '' }; }
      seen.push(n.key); out.push(n);
    }
    std.filter(s => !seen.includes(s.key)).forEach(s => out.push(s.keep ? s : Object.assign(s, { off: true, must: all })));
    o.qs = out.filter(q => !q.keep).concat(std.filter(s => s.keep).map(s => out.find(q => q.key === s.key)));
    const asked = o.qs.filter(q => !q.keep && !q.off); if (o.mode !== 'none' && asked.length) o.mode = asked.every(q => q.must) ? 'must' : 'skip'; return o;
  }
  // his defaults never hold what he knows about one home
  const asDefault = set => { const s = clean(set); s.qs.forEach(q => { delete q.known; }); return s; };
  const FACE = ['key', 'gate', 'step', 'lead', 'text', 'type', 'choices', 'other', 'when', 'keep'];
  // what is asked, and all a seller's page is ever given: nothing he knows already, nothing switched off, and nothing of his own workings
  function face(set, withTim) {
    const S = clean(set), by = k => S.qs.find(q => q.key === k), out = { mode: S.mode, still: false, qs: [] }; if (S.mode === 'none') return out;
    const met = by('pri_met_all'), spoke = by('pri_spoke'), close = by('pri_close'), no = !spoke.off && spoke.known && spoke.known.pick === 'No';
    out.still = !met.off && !!met.known && met.known.pick === STILL && !no;
    S.qs.forEach(q0 => {
      let q = q0; if (q.off || q.known || (q.tim && !withTim)) return;
      if (q.key === 'pri_sign' && !close.off && close.known && close.known.pick === 'Yes') return;
      const o = {}; FACE.forEach(k => { o[k] = q[k]; }); if (!q.keep) o.must = q.must;
      if (q.when) { const w = by(q.when); if (w.known && !w.off && w.known.pick && w.known.pick !== 'Yes') return; if (w.off || w.known) o.when = ''; }
      if (q.link && !withTim && q.text === STANDARD().find(x => x.key === q.key).text) Object.assign(o, q.link);
      out.qs.push(o);
    });
    return out;
  }
  // whether a question on a seller's page has to be answered. Before 134 the whole appraisal said
  const needed = (F, q) => typeof q.must === 'boolean' ? q.must : F.mode === 'must';
  const comma = n => '$' + Math.round(n).toLocaleString('en-NZ');
  const day = d => { const x = new Date(String(d) + 'T12:00:00'); return isNaN(x) ? '' : x.toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric' }); };
  // what an answer may hold (the database's ask_answer), or null when there is nothing in it
  function answerOf(q, v) {
    if (!q || !isObj(v)) return null; const o = { q: q.text, type: q.type }, text = (typeof v.text === 'string' ? v.text : '').trim().slice(0, LEN.answer), has = t => q.choices.some(x => x.t === t);
    if (q.type === 'text' && text) o.text = text;
    if (q.type === 'choice') { if (has(v.choice)) o.choice = v.choice; else if (q.other && text) o.text = text; }
    if (q.type === 'many' && Array.isArray(v.choices)) { const L = q.choices.map(x => x.t).filter(t => v.choices.includes(t)); if (L.length) { o.choices = L; o.choice = L.join(', '); } }
    if (q.type === 'date') { if (v.choice === NO_DATE) o.choice = NO_DATE; else { if (/^\d{4}-\d{2}-\d{2}$/.test(String(v.date || '')) && !isNaN(new Date(v.date + 'T12:00:00Z'))) o.date = v.date; if (text) o.text = text; } }
    if (q.type === 'money') { const n = v.amount; if (v.choice === NOT_SURE) o.choice = NOT_SURE; else if (Number.isInteger(n) && n > 0 && n <= MAX_AMOUNT) { o.amount = n; o.text = comma(n); } }
    return Object.keys(o).length > 2 ? o : null;
  }
  const same = (a, b) => ['text', 'choice', 'date', 'amount'].every(f => ((a || {})[f] || '') === ((b || {})[f] || ''));
  const words = a => !a ? '' : [a.choice, a.date ? day(a.date) : '', a.text].filter(Boolean).join('. ');

  // ── where they are. A: their answers by key. G: what the record of the gates says: { price: { skipped: [] }, campaign, fee: { ready, everyone }, changed } ──
  const pick = (A, k) => ((A || {})[k] || {}).choice || '';
  // the last thing they said about signing today
  const saidNo = (A, G) => !(G && G.changed) && (pick(A, 'pri_o_sign') === 'Not today' || !!(G && G.fee && G.fee.ready === false) || (pick(A, 'pri_close') === 'Not today' && pick(A, 'pri_o_sign') !== 'Yes'));
  const saidYes = (A, G) => !!(G && G.changed) || pick(A, 'pri_o_sign') === 'Yes' || (pick(A, 'pri_close') === 'Yes' && pick(A, 'pri_o_sign') !== 'Not today');
  const stillSeeing = (F, A) => !!F.still || pick(A, 'pri_met_all') === STILL;
  // the questions a gate asks as things stand. The pick between agents moves to the separate page for a seller who still has some to see
  function live(F, gate, A, G) {
    const still = stillSeeing(F, A), here = F.qs.filter(q => q.gate === gate || (gate === 'others' && q.key === 'pri_preferred')); if (gate === 'others') return here.map(q => q.key === 'pri_preferred' ? Object.assign({}, q, { gate: 'others', step: 1, lead: '' }) : q).sort((a, b) => a.step - b.step);
    return here.filter(q => (!q.when || pick(A, q.when) === 'Yes') && !(q.key === 'pri_preferred' && still) && !(q.key === 'pri_sign' && saidYes(A, G)));
  }
  const skipped = (G, gate, k) => !!(G && G[gate] && Array.isArray(G[gate].skipped) && G[gate].skipped.includes(k));
  // one skipped before he made it required is asked again. Not in his own look at it, where he can go on without answering (F.look)
  const waiting = (F, gate, A, G) => live(F, gate, A, G).filter(q => !q.keep && !(A || {})[q.key] && !(skipped(G, gate, q.key) && (F.look || !needed(F, q))));
  // the required questions that are never reached if this one is skipped: those after a Yes to it, and the separate page
  const leadsTo = (S, q) => { const met = S.qs.find(x => x.key === 'pri_met_all'), asks = !met.off && !met.known; return S.qs.filter(x => x.must === true && !x.off && !x.known && (x.when === q.key || (asks && x.gate === 'others' && ['pri_spoke', 'pri_met_all'].includes(q.key)))); };
  // the first gate still closed on the way to a page, or '' when the way is open. The fee's own (who's here, ready to sign) is the page's to ask each time
  // An appraisal without one of those pages asks its questions before the next page it does have
  const ORDER = [['price', 'price'], ['campaign', '2']];
  const closedOn = (F, page, A, G, pages) => { const P = (pages || ['1', 'price', '2', '3']), to = P.indexOf(String(page)); for (const [g, p] of ORDER) { const at = P.indexOf(P.includes(p) ? p : ['2', '3'].find(x => P.includes(x))); if (at > 0 && at <= to && waiting(F, g, A, G).length) return g; } return ''; };
  // several people's gates as one: the latest word on each. A "changed" since taken back (no) is as if it was never said
  // whole: with the taken back one left in, for joining again
  const joinGates = (L, whole) => { const o = {}; (L || []).forEach(g => Object.keys(g || {}).forEach(k => { if (!o[k] || !(new Date(g[k].at) < new Date(o[k].at))) o[k] = g[k]; })); if (!whole && o.changed && o.changed.no) delete o.changed; return o; };
  // an answer the database has read and won't take. Anything else (no signal, signed out, a timeout) is only not yet
  const refused = e => /^(P0001|22|23)/.test(String((e && e.code) || '')) && !/^(Agent only|Not found)\.?$/.test(String((e && e.message) || ''));

  // what is wrong with one of his questions as he has it: clean() would leave something of it out. '' when it is all kept
  function lacks(q) {
    const own = KEY_RE.test(q.key), L = Array.isArray(q.choices) ? q.choices : [];
    if (!one(q.text)) return own ? 'It needs its wording, or it isn\'t kept.' : 'It goes back to its standard words while this is blank.';
    if (q.gate !== 'others' && !one(q.lead)) return own ? 'Add a lead-in, so they know why you\'re asking.' : 'It goes back to its standard lead-in while this is blank.';
    if (['choice', 'many'].includes(q.type) && !q.locked) { if (L.some(c => one(c.t).length > LEN.choice)) return `Keep each choice under ${LEN.choice} letters. A longer one isn't kept.`; if (L.some(c => one(c.d).length > LEN.about)) return `Keep what follows the colon under ${LEN.about} letters. Anything longer isn't kept.`;
      if (new Set(L.map(c => one(c.t)).filter(Boolean)).size < MIN_CH) return own ? 'Add at least two choices. Until then it asks for a typed answer.' : 'Add at least two choices. Until then it keeps its standard ones.'; if (L.length > MAX_CH) return `Only the first ${MAX_CH} choices are kept.`; }
    return '';
  }

  // ── his side ──
  // every question in a set beside what is known of it: { key, gate, text, says, how: 'told' | 'known' | 'skipped' | 'none' }
  function told(set, A, G) {
    const S = clean(set), F = face(S, true), still = stillSeeing(F, A), none = k => S.qs.find(q => q.key === k);
    return S.qs.filter(q => !q.keep && !q.off).map(q => { const a = (A || {})[q.key], cap = q.text.charAt(0).toUpperCase() + q.text.slice(1); if (q.gate === 'others' && !a && !q.known && !still) return null;
      if (q.when && !a && !q.known && pick(A, q.when) !== 'Yes' && !none(q.when).known && !none(q.when).off) return null;
      const says = q.key === 'pri_close' && G && G.changed && pick(A, 'pri_close') === 'Not today' ? 'Yes, after first saying not today' : words(a);
      return a ? { key: q.key, gate: q.gate, text: cap, says, how: 'told' } : q.known ? { key: q.key, gate: q.gate, text: cap, says: [q.known.pick, q.known.note].filter(Boolean).join('. '), how: 'known' }
        : { key: q.key, gate: q.gate, text: cap, says: skipped(G, q.gate, q.key) || (still && q.key === 'pri_preferred' && skipped(G, 'others', q.key)) ? 'Skipped' : 'Not answered', how: skipped(G, q.gate, q.key) ? 'skipped' : 'none' }; }).filter(Boolean);
  }
  // his triangle's suggestions from these answers, and from what he knows. Each { met: true | false | null, why }
  function triangle(set, A, ranges) {
    const S = clean(set), hi = Math.max(0, ...((ranges || []).map(r => +r.high || 0))), out = {}, said = q => (A || {})[q.key] || (q.known ? { choice: q.known.pick, text: q.known.note } : null);
    ['time', 'motivation', 'price'].forEach(corner => { let best = null;
      S.qs.filter(q => q.counts === corner && !q.off).forEach(q => { const a = said(q); if (!a) return; let r = null; const at = q.choices.findIndex(x => x.t === a.choice);
        if (q.type === 'choice' && at >= 0) r = { met: at < q.meets, why: '"' + a.choice + '"' };
        else if (q.type === 'date') r = a.date && a.text ? { met: true, why: 'A date (' + day(a.date) + ') with a consequence: ' + a.text.slice(0, 90) } : a.date ? { met: false, why: 'A date (' + day(a.date) + '), but nothing on what happens if it passes' } : a.choice ? { met: false, why: '"' + a.choice + '"' } : a.text ? { met: null, why: '"' + a.text.slice(0, 80) + '"' } : null;
        else if (q.type === 'money') r = a.amount ? !hi ? { met: null, why: 'Needs ' + comma(a.amount) + ' in the hand; no range to compare it with' } : a.amount <= hi ? { met: true, why: 'Needs ' + comma(a.amount) + ' in the hand, within or below the range' } : { met: false, why: 'Needs ' + comma(a.amount) + ' in the hand, above the range' } : null;
        else if (a.text) r = { met: null, why: '"' + a.text.slice(0, 80) + '"' };
        if (r && (!best || (r.met === false && q.type === 'money') || (r.met === true && best.met !== true && !best.money) || (best.met === null && r.met === false))) best = Object.assign(r, { money: q.type === 'money' && r.met === false }); });
      out[corner] = best ? { met: best.met, why: best.why } : { met: null, why: 'Not answered yet' }; });
    return out;
  }
  const API = { MODES, GATES, TYPES, TYPE_NAMES, LEN, MAX_QS, MIN_CH, MAX_CH, MAX_AMOUNT, GATE, STEPS, STILL, NO_DATE, NOT_SURE, QUOTE, READY, STANDARD, newKey, lacks, clean, asDefault, face, needed, answerOf, same, words, comma, pick, saidNo, saidYes, stillSeeing, live, waiting, closedOn, leadsTo, joinGates, refused, skipped, told, triangle };
  root.ASK = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
