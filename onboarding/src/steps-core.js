// The appraisal's set-up as steps, in the order the sellers read it (Tim, 28 December 2026: there was "no rhyme or reason" to where things
// were set, so page one is the market, page two is exposure, page three the finer details). Rules only: no page, no database. Which boxes
// belong to which step, what a step still needs, and how far he is. The boxes themselves are the set-up's and Sections' own (app.js).
(function (root) {
  'use strict';
  // page: the heading the step starts. tpl: a template has this step too (comparables belong to one home)
  const STEPS = [
    { n: 1, name: 'The home and owners', what: 'Your fee for them, who it\'s for, the suburb and the header.', page: 'Page one: where it sits in the market', tpl: 'The template and its header' },
    { n: 2, name: 'What you heard', what: 'What they told you, your note, and a hello on video.', tpl: 'Your note to them' },
    { n: 3, name: 'Comparables and the market', what: 'The homes that show where theirs sits.' },
    { n: 4, name: 'Your price', what: 'Your range, what to do before selling, and your words beside it.', tpl: 'Price wording' },
    { n: 5, name: 'How it sells', what: 'The way of selling, the weeks and the start date.', page: 'Page two: what gets it seen', tpl: 'How it sells' },
    { n: 6, name: 'Buyers and marketing', what: 'The mockup listing, the buyers, the plan and your reviews.', tpl: 'Marketing' },
    { n: 7, name: 'Details and sign-up', what: 'Key documents, your closing words and the questions they answer.', page: 'Page three: the finer details', tpl: 'Details and closing words' },
  ];
  const CHECK = 8, LAST = STEPS.length;   // 8: Check and send
  // the boxes each step saves. SET: the set-up's own (apsRaw); WORDS: Sections' words, kept on the device until he saves; SEC: what Sections
  // writes into the set-up from that step
  const SET = { 1: ['fee', 'preparedFor', 'suburb', 'suburbLink'], 2: ['note'], 4: ['ranges', 'prep', 'priceWording', 'basis'], 5: ['campaign', 'method', 'methodFigure', 'methodText', 'startDate'], 6: ['plan', 'planSel', 'plansOff'],
    7: ['docs', 'closer', 'priorities'], 8: ['words', 'dalmore', 'order', 'off', 'private_notes'] };
  const TPL_ONLY = { 1: ['name', 'suburbs'] }, WORDS = { 2: ['lines', 'pv'], 6: ['adTitle', 'adBody', 'buyText', 'buyTags'], 8: ['notes'] }, SEC = { 1: ['header', 'headerOpt'], 2: ['heard', 'intro', 'pvideo'], 6: ['home', 'buyers', 'reviews'] };
  const setKeys = (n, tpl) => tpl && TPL_ONLY[n] ? TPL_ONLY[n] : SET[n] || [], wordKeys = n => WORDS[n] || [], secKeys = n => SEC[n] || [];
  // the step a box is on, for words kept from another step (0: only on the one long page, as the browser tabs are)
  const stepOf = f => { const m = [SET, TPL_ONLY, WORDS, SEC].map(x => Object.keys(x).find(n => x[n].includes(f))).find(Boolean); return m ? +m : f === 'clip' ? 1 : 0; };
  // one short process (138): each thing he can add to a short appraisal has a screen of its own, which is the same boxes and no others. SET, WORDS and SEC as above
  const X = { fee: [['fee']], tpl: [['suburb', 'suburbLink']], note: [['note'], ['lines', 'pv'], ['heard', 'intro', 'pvideo']], head: [[], [], ['header', 'headerOpt']], price: [['ranges', 'priceWording']], prep: [['prep']], how: [SET[5]], home: [[], ['adTitle', 'adBody'], ['home']],
    buy: [[], ['buyText', 'buyTags'], ['buyers']], mkt: [SET[6]], rev: [[], [], ['reviews']], up: [['closer', 'priorities']], docs: [['docs']], words: [SET[8], ['notes']], comps: [[]] };
  const XSTEP = { fee: 1, tpl: 1, price: 4, docs: 7, words: 8, comps: 3 }, XNAME = { fee: 'Your fee for them', tpl: 'Template and suburb', price: 'Price ranges and wording', docs: 'Key documents', words: 'Headings, order and private notes', comps: 'Comparables' };
  const extraKeys = k => (X[k] || [])[0] || [], extraWords = k => (X[k] || [])[1] || [], extraSec = k => (X[k] || [])[2] || [], extraOf = f => Object.keys(X).find(k => X[k].some(l => l.includes(f))) || (f === 'clip' ? 'head' : '');
  const list = tpl => tpl ? STEPS.filter(s => s.tpl) : STEPS;
  const step = n => STEPS.find(s => s.n === +n) || null;
  const nameOf = (n, tpl) => +n === CHECK ? tpl ? 'Headings and order' : 'Check and send' : tpl ? step(n).tpl : step(n).name;
  // the one before or after, or null
  const near = (n, by, tpl) => { const L = list(tpl).map(s => s.n).concat(CHECK), i = L.indexOf(+n) + by; return i >= 0 && i < L.length ? L[i] : null; };
  const said = v => String(v == null ? '' : v).trim();
  // what the appraisal can't be written without, in his words, or ''
  function needs(rec, n) {
    const s = (rec && rec.setup) || {}, r = ((rec && rec.fields) || {}).ranges;
    if (+n === 1) return said(s.preparedFor != null ? s.preparedFor : rec && rec.prepared_for) ? '' : 'who it\'s for';
    if (+n === 4) return Array.isArray(r) && r.length && r.every(x => +x.low > 0 && +x.high > +x.low && said(x.option)) ? '' : 'your price range';
    if (+n === 5) return (s.campaign || {}).kind ? s.method ? '' : 'the sale method' : 'how long the campaign should be';
    if (+n === 6) return s.plan ? '' : 'the marketing plan you recommend';
    return '';
  }
  // the steps he has looked at and moved on from. Kept with the appraisal's own id, so a copy of its set-up (an updated version) starts afresh
  const ticked = rec => { const t = ((rec && rec.setup) || {}).steps; return t && t.a === rec.id && Array.isArray(t.done) ? t.done.map(Number).filter(n => step(n)) : []; };
  // a step he hasn't been to is "to look at", even where it has something to fill in; one he has been to and left short needs him
  const stateOf = (rec, n) => { const been = ticked(rec).includes(+n); return needs(rec, n) ? 'needs' : been ? 'done' : 'look'; };
  const doneCount = rec => STEPS.filter(s => stateOf(rec, s.n) === 'done').length;
  // where Carry on goes: the first step not done, else Check and send
  const next = rec => { const s = STEPS.find(x => stateOf(rec, x.n) !== 'done'); return s ? s.n : CHECK; };
  const missing = rec => STEPS.map(s => ({ n: s.n, name: s.name, need: needs(rec, s.n) })).filter(x => x.need);
  const tick = (rec, n) => ({ a: rec.id, done: [...new Set(ticked(rec).concat(+n))].sort((a, b) => a - b) });
  const PILL = { done: 'Done', needs: 'Needs you', look: 'To look at' };
  const upNext = rec => { const n = next(rec); return n === CHECK ? 'Next: check and send.' : `Next: ${nameOf(n)}.`; };
  const API = { STEPS, CHECK, LAST, PILL, list, step, nameOf, near, needs, stateOf, doneCount, next, upNext, missing, tick, setKeys, wordKeys, secKeys, stepOf, X, XSTEP, XNAME, extraKeys, extraWords, extraSec, extraOf };
  root.APST = API;
  if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
