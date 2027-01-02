// Appraisal views (migration 032): draws one appraisal record (sections in JSON, plus the fields Tim edits) as plain HTML.
// No database, no page state: the portal page in app.js loads the record, draws it with APPR.render and saves the fields.
// This is the seed of the full Appraisal page, so nothing here knows about any one property.
//
// Section types: heading, para (cls 'lede' for the opening), list (ordered), table (head, rows), note (small print),
// ranges (the options table from fields.ranges), method (the recommended method's sentence), wave (the buyer-wave graph),
// methods (the ways-to-sell table, with the recommended one marked). Phase A (033): byline, opinion, campaign, methodcards, plans,
// panel. Phase B (036): header, intro, heard, home, buyers, reviews (each with a stage, and nothing drawn when empty).
// Text may hold **bold**, [words](https://link), a bare https:// link, and the tokens {{range:<key>}}, {{bedrooms}}, {{method}} and
// {{reach}} (how to reach Tim, as his Call, Text and Email switches allow: see reachText).
(function () {
  'use strict';
  const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const dollars = n => '$' + Math.round(Number(n) || 0).toLocaleString('en-NZ');
  const fmtRange = r => r ? dollars(r.low) + ' to ' + dollars(r.high) : '';
  const rangeOf = (f, k) => ((f && f.ranges) || []).find(r => r && String(r.key) === String(k));
  // the wording rules for anything a vendor sees: condition is "current condition", never "as is"; no fee or commission
  const BANNED = [/\bas[\s-]+is\b/i, /\bfees?\b/i, /\bcommissions?\b/i];
  // 053 (Tim, 2 December 2026): the fee message says where fee wording can go
  const FEE_WHERE = 'Fees can only be mentioned in the closing panel\'s blurb (under Closing panel). Please move these words there.';
  const feeWords = t => BANNED[1].test(String(t || '')) || BANNED[2].test(String(t || ''));
  const wordingProblem = t => { const s = String(t || ''); if (BANNED[0].test(s)) return 'Please write "current condition" rather than "as is".'; if (feeWords(s)) return FEE_WHERE; return ''; };
  // 050 (Tim, 1 December 2026): the closing panel's blurb and the Your priorities opening line may talk about the fee in words, but never
  // a figure. Only text kept under these two keys; everything else keeps the rule above. The database's appraisal_wording_problem is the same.
  const FEE_KEYS = ['feeBlurb', 'feePreamble'];
  const FIGURE_PROBLEM = 'The closing words can mention fees, but never a figure. Take out any numbers, dollar signs or percentages.';
  const figureProblem = t => /[0-9$%]|\bper ?cent\b|\bpercent\b/i.test(String(t || '')) ? FIGURE_PROBLEM : '';
  function wordingOf(v) {
    const plain = [], fee = [];
    const walk = (x, inFee) => { if (typeof x === 'string') (inFee ? fee : plain).push(x); else if (Array.isArray(x)) x.forEach(y => walk(y, inFee)); else if (x && typeof x === 'object') Object.keys(x).forEach(k => walk(x[k], inFee || FEE_KEYS.includes(k))); };
    walk(v, false);
    const f = fee.join(' ');
    const t = plain.join(' ');
    if (BANNED[0].test(t) || BANNED[0].test(f)) return wordingProblem('as is');
    return wordingProblem(t) || figureProblem(f);
  }

  // one line of text: escaped first, then tokens, bold and links
  function inline(text, f) {
    let s = esc(reachPlain(text));
    s = s.replace(/\{\{range:([A-Za-z0-9_-]{1,20})\}\}/g, (m, k) => { const r = rangeOf(f, k); return r ? '<span class="apv-fig" data-range="' + esc(k) + '">' + esc(fmtRange(r)) + '</span>' : ''; });
    s = s.replace(/\{\{bedrooms\}\}/g, () => '<span data-f="bedrooms">' + esc((f && f.bedrooms) || '') + '</span>');
    s = s.replace(/\{\{method\}\}/g, () => '<span data-f="method">' + esc(((f && f.method) || {}).name || '') + '</span>');
    s = s.replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>');
    s = s.replace(/\[([^\]]+)\]\((https:\/\/[^\s)]+)\)/g, '<a href="$2" target="_blank" rel="noopener">$1</a>');
    s = s.replace(/(^|[\s(])(https:\/\/[^\s<)]+)/g, (m, a, u) => a + '<a href="' + u + '" target="_blank" rel="noopener">' + u + '</a>');
    return s;
  }
  // a table that never scrolls sideways: on a phone each row becomes a card, each cell labelled by its column
  function table(head, rows, opts) {
    const o = opts || {};
    return '<table class="apv-tbl' + (o.cls ? ' ' + o.cls : '') + '">' + (head && head.length ? '<thead><tr>' + head.map(h => '<th scope="col">' + inline(h, o.f) + '</th>').join('') + '</tr></thead>' : '')
      + '<tbody>' + rows.map((r, i) => '<tr' + (o.rowAttr ? o.rowAttr(r, i) : '') + '>' + r.map((c, j) => '<td data-h="' + esc(head && head[j] ? String(head[j]).replace(/\*\*/g, '') : '') + '">' + (j === 0 && o.firstExtra ? o.firstExtra(r, i) : '') + inline(c, o.f) + '</td>').join('') + '</tr>').join('') + '</tbody></table>';
  }
  function wave(sec) {
    const bars = (sec.bars || []).filter(b => b && isFinite(+b.pct));
    const peak = Math.max(1, ...bars.map(b => +b.pct)); const mk = +sec.marker || 0;
    const early = bars.slice(0, mk).reduce((s, b) => s + (+b.pct), 0);
    const sub = String(sec.subtitle || '').replace(/\{\{early\}\}/g, String(early));
    const cols = bars.map((b, i) => '<div class="apv-wcol' + (i < mk ? ' on' : '') + (mk && i === mk ? ' after-mark' : '') + '"><div class="apv-wbar-wrap"><span class="apv-wpct">' + esc(b.pct) + '%</span><div class="apv-wbar" style="height:' + Math.round(+b.pct / peak * 100) + '%" title="' + esc((b.label || '') + ': about ' + b.pct + '% of interested buyers') + '"></div></div><span class="apv-wlab">' + esc(b.label) + '</span></div>').join('')
      + (sec.tail ? '<div class="apv-wcol tail"><div class="apv-wbar-wrap"><span class="apv-wtrickle">' + esc(sec.trickle || '') + '</span><div class="apv-wdots"></div></div><span class="apv-wlab">' + esc(sec.tail) + '</span></div>' : '');
    // the sample's bracket over the first wave: the share of buyers the bars add up to (a figure from the bars, never invented)
    const total = bars.reduce((s, b) => s + (+b.pct), 0);
    const brack = bars.length ? '<div class="apv-wbrack" style="grid-column:1 / span ' + bars.length + '"><span>' + esc(Math.round(total) + '% of buyers') + '</span></div>' : '';
    return '<figure class="apv-wave" role="img" aria-label="' + esc(sec.title || '') + '"><figcaption><strong>' + esc(sec.title || '') + '</strong><span>' + esc(sub) + '</span></figcaption>'
      + (mk ? '<p class="apv-wmark">' + esc(sec.markerLabel || '') + '</p>' : '')
      + '<div class="apv-wgrid" style="--mk:' + mk + ';--n:' + (bars.length + (sec.tail ? 1 : 0)) + '">' + brack + cols + '</div>'
      + (sec.caption ? '<p class="apv-wcap">' + inline(sec.caption) + '</p>' : '') + '</figure>';
  }
  const methodMatch = (name, rowName) => !!name && String(rowName || '').toLowerCase().indexOf(String(name).toLowerCase()) === 0;
  function section(sec, f, ev) {
    if (!sec || typeof sec !== 'object') return '';
    switch (sec.type) {
      case 'heading': return '<h2>' + inline(sec.text, f) + '</h2>';
      // a paragraph built round how to reach Tim ({{reach}}) is left out when every way to reach him is off (off means off)
      case 'para': if (/\{\{reach\}\}/.test(String(sec.text || '')) && !reachPlain(sec.text).trim()) return '';
        return '<p' + (sec.cls === 'lede' ? ' class="apv-lede"' : '') + '>' + inline(sec.text, f) + '</p>';
      case 'note': return '<p class="apv-note">' + inline(sec.text, f) + '</p>';
      case 'byline': return '<p class="apv-by">' + inline(sec.text, f) + '</p>';
      // an ordered list reads as the sample's steps: numbered cards in a row (two to a row on a phone)
      case 'list': { const t = sec.ordered ? 'ol' : 'ul'; return '<' + t + ' class="apv-list' + (sec.ordered ? ' apv-steps' : '') + '">' + (sec.items || []).filter(x => !/\{\{reach\}\}/.test(String(x || '')) || reachPlain(x).trim()).map(x => '<li>' + inline(x, f) + '</li>').join('') + '</' + t + '>'; }
      case 'table': return table(sec.head || [], sec.rows || [], { f });
      case 'ranges': return table(sec.head || ['Option', 'What it involves', 'Range'], ((f && f.ranges) || []).map(r => [r.option || '', r.involves || '', fmtRange(r)]),
        { f, cls: 'apv-ranges', rowAttr: (r, i) => ' data-range-row="' + esc(((f.ranges || [])[i] || {}).key || '') + '"' });
      case 'method': return '<p class="apv-method" data-f="method-text">' + inline(((f && f.method) || {}).text || '', f) + '</p>';
      case 'methods': { const nm = ((f && f.method) || {}).name;
        return table(sec.head || [], sec.rows || [], { f, cls: 'apv-methods', rowAttr: r => methodMatch(nm, r[0]) ? ' class="apv-rec"' : '', firstExtra: r => methodMatch(nm, r[0]) ? '<span class="apv-tag">Recommended</span> ' : '' }); }
      case 'wave': return wave(sec);
      // LW3 phase A (033): the sections the set-up page writes
      case 'opinion': return opinion(sec, f);
      case 'campaign': return '<div class="apv-camp' + ((sec.bars || []).length + (sec.tail ? 1 : 0) > 9 ? ' dense' : '') + '">' + wave(sec) + '</div>';
      case 'methodcards': return methodCards(sec);
      case 'plans': return plans(sec, f);
      case 'panel': return '<aside class="apv-panel"><h3 class="apv-panel-h">' + inline(sec.title, f) + '</h3>' + (sec.items || []).map(x => '<p>' + inline(x, f) + '</p>').join('') + aboutBits() + '</aside>';
      // LW3 phase B (036): each draws its own heading, and nothing at all when it has nothing to show (Tim, 28 November 2026)
      case 'header': return hero(sec, ev);
      case 'intro': return intro(sec, ev);
      case 'heard': return heard(sec, f);
      case 'home': return home(sec, ev);
      case 'buyers': return buyers(sec, f);
      case 'reviews': return reviews(sec, ev);
      case 'prep': return prep(sec, f);
      case 'pvideo': return pvideo(sec);
      case 'docs': return docsSection(sec, ev);
      case 'closer': return closerSection(sec, f, DRAW_SECS);
      default: return '';
    }
  }
  // the opinion of price: one row per part Tim appraised, always labelled as an appraisal, not a registered valuation
  const VALUATION_LABEL = 'This is an appraisal, not a registered valuation: my opinion of the range buyers are likely to pay, from recent sales and the market today.';
  // The price pyramid (Tim, 28 November 2026, from his "price range presentation illustration" chat): buyers stacked in four bands,
  // widest at the base, green, yellow, orange and a red peak. Every band is named by position and label as well as colour.
  // The cherries edition (Tim, 30 November 2026): "Can we make a cherries edition of the price estimate graphic?", with his own photo of
  // cherries stacked in a pyramid on a plate (onboarding/assets/cherries.webp, his to publish). At 12:31pm: "what i really want to
  // convey, is that the cherry on top is found within the estimate range". So the range runs from just under the bottom of the top
  // cherry ("Got to be better than", his lower figure; 3:01pm) to its top ("Top of range", his upper figure), and the cherry on
  // top is "set by competition between buyers, within the range" ("it is the market evidence, not my feelings": never "my range"). The
  // cherry on top never carries a number of its own. The cherries replace the coloured pyramid; the pyramid stays as the fallback if
  // the photo can't load, on the same rule: its bracket wraps the red peak alone, from its base to its tip.
  // One text alternative for screen readers.
  // Tim's price wording (approved 8:00pm, 28 November 2026; it replaced the cherry wording): how the market behaves, not about him.
  // It follows the graphic and the range figures, so "the range above" is true.
  const PRICE_WORDING = 'How buyers set the price. Buyers stack up like a pyramid: many at the base, fewer at each level, and at the top the one buyer who wants your home more than anyone else. That buyer only reaches their best price while the buyers beneath them are still in the running. My job is to keep every genuine buyer in contention, so competition does the lifting. The range above is where I expect the market to land today. It is a guide, not a ceiling, and nothing pleases me more than proving it wrong.';
  const rangeAlt = r => 'Appraisal range ' + dollars(r.low) + ' to ' + dollars(r.high) + '. The cherry on top, set by competition between buyers, is within the range.';
  const svgT = (x, y, txt, cls, anchor) => '<text x="' + x + '" y="' + y + '"' + (cls ? ' class="' + cls + '"' : '') + (anchor ? ' text-anchor="' + anchor + '"' : '') + '>' + esc(txt) + '</text>';
  // the coloured pyramid (the fallback): the bracket wraps the red peak, from its base to its tip
  // k: the smaller pile (047) draws the pyramid at k of its size on the same base line, its labels the same size
  // bare: one of a pair (look 6 on), whose "Cherry on top" explainer and "Widest base" caption are drawn once for the pair, not here
  function pyramidSvg(r, k, bare) {
    const z = k > 0 && k < 1 ? k : 1;
    const AX = 150, H = Math.round(236 * z), TOP = 76 + (236 - H), HALF = Math.round(104 * z);   // apex x, apex y, height, half the base
    const at = d => [AX - HALF * d / H, AX + HALF * d / H];   // the pyramid's edges, d below the apex
    // bands from the apex down: red, orange, yellow, green (widest)
    const B = [['red', 0, 84], ['orange', 84, 136], ['yellow', 136, 184], ['green', 184, 236]].map(([c, a, b]) => [c, Math.round(a * z), Math.round(b * z)]);
    const poly = ([k, a, b]) => { const [l1, r1] = at(a), [l2, r2] = at(b); return '<polygon class="apv-pyr-' + k + '" points="' + [[l1, TOP + a], [r1, TOP + a], [r2, TOP + b], [l2, TOP + b]].map(p => p.map(n => Math.round(n * 10) / 10).join(',')).join(' ') + '"/>'; };
    const yTop = TOP, yLow = TOP + Math.round(84 * z), BX = AX + 122, TX = BX + 12;
    const dy = Math.round((84 - (yLow - yTop)) / 2), lt = yTop - dy, ll = yLow + dy;   // the labels keep the full spacing (047)   // the bracket wraps the red peak alone: its tip to its base (Tim, 30 November 2026, 3:01pm)
    const alt = rangeAlt(r), t = svgT;
    const lead = y => { const [, re] = at(y - TOP); return '<line class="apv-pyr-lead" x1="' + Math.round(re + 3) + '" y1="' + y + '" x2="' + BX + '" y2="' + y + '"/>'; };
    return '<svg viewBox="0 0 440 350" role="img" aria-label="' + esc(alt) + '" class="apv-pyr-svg"><title>' + esc(alt) + '</title>'
      + B.map(poly).join('')
      + (bare ? '' : t(AX - 16, 22, 'Cherry on top', 'apv-pyr-k apv-cher-a', 'end') + t(AX - 16, 40, 'set by competition', 'apv-pyr-s', 'end') + t(AX - 16, 56, 'between buyers,', 'apv-pyr-s', 'end') + t(AX - 16, 72, 'within the range', 'apv-pyr-s', 'end')
        + '<line class="apv-pyr-lead" x1="' + (AX - 12) + '" y1="18" x2="' + (AX - 2) + '" y2="' + (TOP - 2) + '"/>')
      + lead(yTop) + lead(yLow)
      + '<path class="apv-pyr-br" d="M' + BX + ',' + yTop + ' h8 V' + yLow + ' h-8"/>'
      + t(TX + 6, lt - 4, 'Top of range', 'apv-pyr-s') + t(TX + 6, lt + 17, dollars(r.high), 'apv-pyr-v apv-cher-hi')
      + t(TX + 6, Math.round((yTop + yLow) / 2) + 5, 'Appraisal range', 'apv-pyr-k')
      + t(TX + 6, ll - 2, dollars(r.low), 'apv-pyr-v apv-cher-lo') + t(TX + 6, ll + 16, 'Got to be better than', 'apv-pyr-s')
      + (bare ? '' : t(AX, TOP + H + 26, 'Widest base: the most buyers', 'apv-pyr-s', 'middle'))
      + '</svg>';
  }
  function pyramid(r, label) {
    return '<figure class="apv-pyr"' + (label ? ' data-pyr="' + esc(r.key) + '"' : '') + '>' + (label ? '<figcaption class="apv-pyr-cap">' + esc(label) + '</figcaption>' : '') + pyramidSvg(r) + '</figure>';
  }
  // the cherries: Tim's photo, cropped to its content (832 x 815; rows 220 to 1035 of his original). In the photo's own pixels: the top
  // of the top cherry at y 80 (his 300), just under the bottom of the top cherry at y 200 (his 420), the top cherry's left side at
  // x 356, y 145, and its right side at about x 470, where both bracket leaders end. At 3:01pm (30 November 2026) Tim moved the foot of
  // the range up: "the base range goes under the bottom of the top cherry, and the to the top remains where it is", so the bracket
  // wraps the top cherry alone and every row below it sits under the range. Two drawings of the same thing: wide (the cherry-on-top label on the
  // left, for one option on a wide screen) and narrow (that label above the photo, for a phone and for several options side by side).
  const SMALL = 0.7;   // the "as it is" pile beside the full one (047)
  const CHERRY = { src: 'https://packages.dunnerstunner.co.nz/onboarding/assets/cherries.webp', w: 832, h: 815, top: 80, low: 200, edgeX: 470, leadX: 356, leadY: 145 };
  // k: the smaller pile (047, Tim, 1 December 2026: the "as it is" estimate, "the same photo scaled down, at about 70 per cent"): the photo
  // and its bracket at k of their size, the drawing as wide as the full one, so its labels stay the same size and readable on a phone
  // bare (one of a pair, look 6 on; Tim, 1 December 2026: "the misalignment of the two piles because of the differing sizes is not visually
  // appealing"): the narrow drawing with no "Cherry on top" explainer and no "Widest base" caption (the pair draws each once), only as tall as
  // the photo and the top label need, and the same few units under the plate on both, so side by side the plates sit on one line
  function cherrySvg(r, wide, k, bare) {
    const z = k > 0 && k < 1 ? k : 1, C0 = CHERRY, t = svgT, alt = rangeAlt(r);
    const C = z === 1 ? C0 : Object.assign({}, C0, { w: Math.round(C0.w * z), h: Math.round(C0.h * z), top: Math.round(C0.top * z), low: Math.round(C0.low * z), edgeX: Math.round(C0.edgeX * z), leadX: Math.round(C0.leadX * z), leadY: Math.round(C0.leadY * z) });
    const fs = wide ? { s: 30, k: 32, v: 56 } : { s: 52, k: 56, v: 84 };
    // the labels keep the full pile's spacing round the bracket's middle, so on the smaller pile (a shorter bracket) they never overlap
    const dy = Math.round(((C0.low - C0.top) - (C.low - C.top)) / 2);
    // wide: [image x, image y, label column's right edge, font sizes]; narrow: the label above the photo; bare: room for "Top of range" only
    const IX = wide ? 330 : 0, IY = bare ? Math.max(0, Math.round(fs.v * 0.75) + Math.round(fs.s * 0.9) + dy - C.top) : wide ? 10 : 210, BX = IX + C.w + 26, TX = BX + 40;
    const W = (wide ? 440 : 600) + IX + C0.w + 66, Hh = IY + C.h + (bare ? 12 : wide ? 60 : 100);
    const yTop = IY + C.top, yLow = IY + C.low;
    const lt = yTop - dy, ll = yLow + dy;
    const lab = bare ? '' : wide
      ? t(IX - 30, IY + C.leadY - 14, 'Cherry on top', 'apv-cher-k apv-cher-a', 'end') + t(IX - 30, IY + C.leadY + 22, 'set by competition', 'apv-cher-s', 'end')
        + t(IX - 30, IY + C.leadY + 54, 'between buyers,', 'apv-cher-s', 'end') + t(IX - 30, IY + C.leadY + 86, 'within the range', 'apv-cher-s', 'end')
        + '<path class="apv-cher-lead" d="M' + (IX - 20) + ' ' + (IY + C.leadY) + ' H' + (IX + C.leadX - 6) + '"/>'
      : t(0, 62, 'Cherry on top', 'apv-cher-k apv-cher-a') + t(0, 132, 'set by competition between buyers, within the range', 'apv-cher-s')
        + '<path class="apv-cher-lead" d="M' + (IX + 330) + ' 156 L' + (IX + C.leadX - 6) + ' ' + (IY + C.leadY) + '"/>';
    return '<svg class="apv-cher-svg ' + (wide ? 'cv-w' : 'cv-n') + (z === 1 ? '' : ' cv-small') + '" viewBox="0 0 ' + W + ' ' + Hh + '" role="img" aria-label="' + esc(alt) + '"><title>' + esc(alt) + '</title>'
      + '<image class="apv-cher-img" href="' + esc(C.src) + '" x="' + IX + '" y="' + IY + '" width="' + C.w + '" height="' + C.h + '"/>'
      + lab
      + '<path class="apv-cher-br" data-top="' + C.top + '" data-low="' + C.low + '" d="M' + (BX - 18) + ' ' + yTop + ' h18 V' + yLow + ' h-18"/>'
      + '<path class="apv-cher-lead" d="M' + (IX + C.edgeX) + ' ' + yTop + ' H' + (BX - 18) + '"/>'
      + '<path class="apv-cher-lead" d="M' + (IX + C.edgeX) + ' ' + yLow + ' H' + (BX - 18) + '"/>'
      // the bracket is short, so (as in the mockup Tim approved) the top label sits above its line, the bottom label below its line, and
      // "Appraisal range" between the two figures
      + t(TX, lt - Math.round(fs.v * 0.75), 'Top of range', 'apv-cher-s') + t(TX, lt + Math.round(fs.v * 0.2), dollars(r.high), 'apv-cher-v apv-cher-hi')
      + t(TX, Math.round((yTop + yLow) / 2) + Math.round(fs.k * 0.35), 'Appraisal range', 'apv-cher-k')
      + t(TX, ll + Math.round(fs.v * 0.4), dollars(r.low), 'apv-cher-v apv-cher-lo') + t(TX, ll + Math.round(fs.v * 0.4) + Math.round(fs.s * 1.3), 'Got to be better than', 'apv-cher-s')
      // the smaller photo is narrower than this line on a phone, so there it starts at the photo's left edge
      + (bare ? '' : z < 1 && !wide ? t(IX, IY + C.h + 70, 'Widest base: the most buyers', 'apv-cher-s') : t(IX + C.w / 2, IY + C.h + (wide ? 44 : 70), 'Widest base: the most buyers', 'apv-cher-s', 'middle'))
      + '</svg>';
  }
  // the cherries for one option: both drawings and the coloured pyramid as the fallback (shown only if the photo fails to load: the page
  // marks the figure "failed"). Font sizes are set in each drawing's own units, so the labels stay readable on a phone and in print.
  // o.small: the smaller pile beside the full one (look 6: the "as it is" estimate, the same photo at about 70 per cent); o.figs: the
  // caption carries the figures as well as the name
  // o.pair: one of a pair (the narrow drawing only, bare: the pair draws the explainer and the base caption once)
  function cherries(r, label, o) {
    const sm = !!(o && o.small), bare = !!(o && o.pair), cap = label ? '<figcaption class="apv-pyr-cap">' + esc(label) + (o && o.figs ? ' <span class="apv-pyr-fig">' + esc(fmtRange(r)) + '</span>' : '') + '</figcaption>' : '';
    return '<figure class="apv-pyr apv-cher' + (sm ? ' small' : '') + '"' + (label ? ' data-pyr="' + esc(r.key) + '"' : '') + '>' + cap
      + '<div class="apv-cher-art">' + (bare ? '' : cherrySvg(r, true, sm ? SMALL : 1)) + cherrySvg(r, false, sm ? SMALL : 1, bare) + '</div><div class="apv-cher-fb">' + pyramidSvg(r, sm ? SMALL : 1, bare) + '</div></figure>';
  }
  // the pair's explainer and base caption, drawn once for both piles (the same words each pile drew before)
  const PAIR_KEY = '<p class="apv-cher-key"><span class="apv-cher-keyk">Cherry on top</span> <span class="apv-cher-keys">set by competition between buyers, within the range</span></p>';
  const PAIR_BASE = '<p class="apv-cher-base">Widest base: the most buyers</p>';
  function opinion(sec, f) {
    const rs = ((f && f.ranges) || []).filter(r => r && r.low > 0 && r.high > 0);
    // the sample's note card: a line in small capitals, then the range in large display type; a part not named "Your home" keeps its name
    const yours = rs.length === 1 && /^\s*your (home|property)\s*$/i.test(String(rs[0].option || ''));
    const body = rs.length === 1 && !sec.table
      ? '<p class="apv-kick">' + esc(OLD_LOOK < 5 ? 'In today\'s market I would expect ' + (yours ? 'your home' : 'it') + ' to sell between' : 'In today\'s market, buyers are expected to pay between') + '</p><p class="apv-opin">' + (yours ? '' : '<span class="apv-opin-part">' + inline(rs[0].option || '', f) + '</span>') + '<span class="apv-fig apv-opin-fig" data-range="' + esc(rs[0].key) + '">' + esc(fmtRange(rs[0])) + '</span></p>'
      : (rs.length ? '<p class="apv-kick">' + (OLD_LOOK < 5 ? 'In today\'s market I would expect buyers to land between' : 'In today\'s market, buyers are expected to land between') + '</p>' : '') + table(sec.head || ['Part', OLD_LOOK < 5 ? 'Where I would expect buyers to land' : 'Where buyers are expected to land'], rs.map(r => [r.option || '', fmtRange(r)]), { f, cls: 'apv-ranges', rowAttr: (r, i) => ' data-range-row="' + esc((rs[i] || {}).key || '') + '"' });
    // the cherries (the pyramid if the photo can't load): one for each part Tim appraised, each labelled when there is more than one; then
    // his price wording
    // from look 6 (047, Tim, 1 December 2026), two ranges are an "as it is" estimate and one with the work done: the first a smaller pile
    // beside the full one, each captioned with its name and figures, one description of both for screen readers
    const pair = OLD_LOOK >= 6 && rs.length === 2;
    const pname = (r, i) => String(r.option || '').trim() || PAIR_NAMES[i];
    const pyr = !rs.length ? '' : pair
      ? '<div class="apv-pyrs many pair" role="group" aria-label="' + esc('Two price estimates. ' + rs.map((r, i) => pname(r, i) + ': ' + fmtRange(r) + '.').join(' ')) + '">' + PAIR_KEY + rs.map((r, i) => cherries(r, pname(r, i), { small: i === 0, figs: true, pair: true })).join('') + PAIR_BASE + '</div>'
      : '<div class="apv-pyrs' + (rs.length > 1 ? ' many' : '') + '">' + rs.map(r => cherries(r, rs.length > 1 ? String(r.option || '') : '')).join('') + '</div>';
    const words = parasNl(String(sec.wording || '')).map(x => reachPlain(x).replace(/\s+/g, ' ').trim()).filter(Boolean);
    const pw = words.length ? '<div class="apv-pw">' + words.map((x, i) => { const m = i === 0 && /^(How buyers set the price\.)\s*(.*)$/.exec(x); return '<p>' + (m ? '<strong>' + esc(m[1]) + '</strong> ' + esc(m[2]) : esc(x)) + '</p>'; }).join('') + '</div>' : '';
    return '<div class="apv-opinion"><div class="apv-opin-card">' + body + '</div>' + pyr + pw + '<p class="apv-valn">' + esc(VALUATION_LABEL) + '</p></div>';
  }
  // every sale method explained, as points that open; the recommended one marked and open (in print, every one is open)
  function methodCards(sec) {
    if (!(sec.items || []).length) return '';   // nothing to explain, nothing drawn (Tim, 28 November 2026)
    return '<div class="apv-mcs">' + (sec.items || []).map(m => { const rec = m.key === sec.rec;
      return '<details class="apv-mc' + (rec ? ' apv-rec' : '') + '" data-method="' + esc(m.key) + '"' + (rec ? ' open' : '') + '><summary><strong>' + esc(m.name) + '</strong>' + (rec ? ' <span class="apv-tag">Recommended</span>' : '') + '</summary>'
        + '<dl><dt>How it works</dt><dd>' + inline(m.how) + '</dd><dt>What it suits</dt><dd>' + inline(m.suits) + '</dd><dt>Worth knowing</dt><dd>' + inline(m.know) + '</dd></dl></details>'; }).join('') + '</div>';
  }
  // the marketing plans as cards that swipe sideways inside their own strip (the page itself never scrolls sideways); Tim's pick first.
  // As in the sample: arrows and a dot for each plan under the strip (screen only; in print every plan is on the page).
  function plans(sec, f) {
    const items = sec.items || [];
    if (!items.length) return '';   // no plan, no strip, no note (Tim, 28 November 2026)
    // look 21 (Tim, 1 January 2027): the list itself is open, with the packages as buttons (pack-ui.js). In print, and if it can't open, the packages in words
    if (OLD_LOOK >= 21 && typeof APL !== 'undefined' && typeof ITEMS !== 'undefined' && APL.boxed(sec.book || 1)) {   // from price list 3: a package's price is without the LIM, which has its own line, and nothing in a package has a price
      const S = sec.start || {}, mine = S.lim_own > 0, more = Object.entries(S).filter(([k]) => k === 'TM' || ITEMS[k] && k !== 'lim'), nm = ([k, n]) => (k === 'TM' ? 'Trade Me Platinum listing' : ITEMS[k].name) + (n > 1 ? ' × ' + n : ''), all = k => APL.recommended(k, APL.bandOf((f || {}).ranges), S, sec.book), P = items.filter(p => p.key !== 'custom' || (p.rec && more.length));
      const price = p => p.key === 'custom' ? APL.price(APL.withLim(all('custom'), true)).total : APL.packPrice(p.key, sec.book) || p.price;
      return '<div data-plan-box></div><div class="apv-packs apv-print-only">' + P.map(p => '<div class="apv-card"><h4>' + esc(p.key === 'custom' ? 'Chosen for your home' : p.name) + ', ' + esc(dollars(price(p))) + ' incl. GST</h4>' + (p.rec ? '<p class="apv-note">Recommended for your home</p>' : '')
        + '<p>' + esc((p.key === 'custom' ? more.map(nm) : p.items || []).join(', ')) + '</p>' + (p.rec && p.key !== 'custom' && more.length ? '<p>Added for your home: ' + esc(more.map(x => nm(x) + (x[0] === 'TM' || ITEMS[x[0]].poa ? '' : ', ' + dollars(APL.unit(x[0], all(p.key).sel, sec.book) * x[1]))).join('; ')) + '</p>' : '') + '</div>').join('')
        + '<p class="apv-note">' + (mine ? 'LIM report: supplied by you.' : 'LIM report: ' + esc(dollars(APL.unit('lim', {}, sec.book))) + ', unless you supply your own.') + '</p>' + (sec.included ? '<p class="apv-note">' + inline(sec.included) + '</p>' : '') + '</div>'; }
    if (OLD_LOOK >= 21) { const P = items.filter(p => p.key !== 'custom' || (p.rec && sec.start)), cost = p => dollars(sec.book && typeof APL !== 'undefined' && APL.packTotal(p.key, APL.bandOf((f || {}).ranges), sec.book) || p.price), own = p => p.rec && sec.start;
      return '<div data-plan-box></div><div class="apv-packs apv-print-only">' + P.map(p => '<div class="apv-card"><h4>' + esc(p.key === 'custom' ? 'Chosen for your home' : p.name) + (own(p) ? '' : ', ' + esc(cost(p)) + ' incl. GST') + '</h4>' + (p.rec ? '<p class="apv-note">Recommended for your home' + (own(p) && p.key !== 'custom' ? ', with changes' : '') + '</p>' : '')
        + '<p>' + esc((own(p) && typeof APL !== 'undefined' && typeof ITEMS !== 'undefined' ? Object.entries(sec.start).filter(([k]) => k === 'TM' || ITEMS[k]).map(([k, n]) => (k === 'TM' ? 'Trade Me Platinum listing' : ITEMS[k].name) + (n > 1 ? ' × ' + n : '')).concat(sec.start.lim_own ? 'LIM report, supplied by you' : []) : p.items || []).join(', ')) + '</p></div>').join('') + (sec.included ? '<p class="apv-note">' + inline(sec.included) + '</p>' : '') + '</div>'; }
    const cards = items.map(p => '<div class="apv-plan' + (p.rec ? ' apv-rec' : '') + '" data-plan="' + esc(p.key) + '" role="listitem">' + (p.rec ? '<span class="apv-tag">Recommended for your home</span>' : '<span class="apv-pill">Also available</span>')
      + '<h3>' + esc(p.name) + '</h3>' + (p.price ? '<p class="apv-plan-price">' + esc(dollars(p.price)) + '</p><p class="apv-plan-gst">Including GST.' + (p.tagline ? ' ' + inline(p.tagline) : '') + '</p>' : (p.tagline ? '<p class="apv-plan-gst">' + inline(p.tagline) + '</p>' : ''))
      + ((p.items || []).length ? '<ul class="apv-tick">' + p.items.map(x => '<li>' + esc(x) + '</li>').join('') + '</ul>' : '')
      + (OLD_LOOK >= 16 ? '<p class="apv-plan-act no-print"><button type="button" class="apv-plan-btn" data-apv-nav data-plan-build="' + esc(p.key) + '">' + (p.key === 'custom' ? 'Build your own here' : 'See or change what\'s in it') + '</button></p>' : '') + '</div>').join('');
    const nav = items.length > 1 ? '<div class="apv-pnav no-print"><button type="button" class="apv-pbtn" data-apv-nav data-apv-plan="-1" aria-label="Previous plan">‹</button>'
      + items.map((p, i) => '<button type="button" class="apv-pdot' + (i ? '' : ' on') + '" data-apv-nav data-apv-plan-i="' + i + '" aria-label="' + esc(p.name + ' plan') + '"' + (i ? '' : ' aria-current="true"') + '></button>').join('')
      + '<button type="button" class="apv-pbtn" data-apv-nav data-apv-plan="1" aria-label="Next plan">›</button></div>' : '';
    return '<div class="apv-plans-wrap"><div class="apv-plans" role="list" tabindex="0" aria-label="Marketing plans">' + cards + '</div>' + nav + '</div>' + (sec.included ? '<p class="apv-note">' + inline(sec.included) + '</p>' : '')
      + (OLD_LOOK >= 16 ? '<div data-plan-box></div>' : '');   // plan-ui.js: the list they build, and what Tim settled
  }

  /* ───────── LW3 phase A: writing the standard sections from Tim's set-up ───────── */
  // the sale methods, in the order they are explained on every appraisal
  const METHODS = [
    { key: 'deadline', name: 'Deadline sale', mark: 'Offers due', how: 'Buyers make their offers by a set date and time. You can still accept an offer before the deadline if it suits you.', suits: 'Most homes. It gathers the first wave of buyers to one decision point, which builds urgency.', know: 'Offers can carry conditions, such as finance or a building report. You choose the offer that suits you best, or none.' },
    { key: 'tender', name: 'Tender', mark: 'Tenders close', how: 'Buyers make sealed offers by a closing date. No buyer sees another buyer\'s offer.', suits: 'Unusual or high-end homes, and sellers who value privacy.', know: 'Because buyers can\'t see each other\'s offers, each tends to put their best offer forward. You choose one, or decline them all.' },
    { key: 'auction', name: 'Auction', mark: 'Auction day', how: 'Buyers bid in the open on auction day. Once bidding passes your reserve, the highest bid buys the home.', suits: 'Homes with strong demand, where buyers competing in the room lifts the price.', know: 'A sale at auction is unconditional, so buyers arrange their finance and reports beforehand. You set the reserve, and can accept an offer before the day.' },
    { key: 'eoi', name: 'Expressions of interest', mark: 'Expressions of interest close', how: 'Buyers register their interest, and what they would offer, by a closing date. We then work with the best of them on the terms.', suits: 'Properties with a narrow pool of buyers, or where buyers may see different uses for it.', know: 'It keeps the conversation open: we can go back to one or more buyers to firm up the price and terms.' },
    { key: 'negotiation', name: 'Negotiation, with or without an asking price', short: 'Negotiation', mark: '', how: 'The home is marketed, with or without an asking price, and buyers make offers whenever they are ready.', suits: 'Homes in a steady market, and sellers happy to take their time.', know: 'With no set date there is less urgency, so offers can be slower to come. An asking price can also set a ceiling on what buyers offer.' },
  ];
  // the ways to sell a seller picks from (look 18; Tim, 29 December 2026: "make pricing the property ... a separate category", "remove the recommended
  // highlight, make the marketing method selectable, and allow me to default select/prefill one"). fig: a figure can go beside its name
  const WAYS_HEADING = 'How would you like to sell?', WAYS = [
    { name: 'By a set date', items: [
      { key: 'deadline', name: 'Deadline sale', what: 'Offers are due by a set day.', more: 'You can accept one sooner if it suits you.' },
      { key: 'auction', name: 'Auction', what: 'Buyers bid in the open on the day.', more: 'You set the reserve. A sale is unconditional.' },
      { key: 'tender', name: 'Tender', what: 'Sealed offers by a closing date.', more: 'No buyer sees another\'s offer.' },
      { key: 'eoi', name: 'Expressions of interest', what: 'Buyers say what they\'d offer by a closing date.', more: 'We then work with the best of them.' }] },
    { name: 'By price or negotiation', items: [
      { key: 'over', name: 'Enquiries over', fig: true, what: 'The figure buyers start from.', more: 'It invites offers above it.' },
      { key: 'from', name: 'Negotiable from', fig: true, what: 'A starting figure, open to offers.', more: 'Buyers know there\'s room to talk.' },
      { key: 'ask', name: 'Asking price', fig: true, what: 'One clear figure.', more: 'It can also set a ceiling on offers.' },
      { key: 'negotiation', name: 'By negotiation', what: 'No figure shown. Buyers offer when they\'re ready.', more: 'With no set day, offers can take longer.' }] }];
  const WAY_LIST = WAYS.flatMap(g => g.items), wayOf = k => WAY_LIST.find(w => w.key === k) || null, OPEN = 'open';   // OPEN: none picked for them
  const wayFigure = (s, k) => { const t = String((s || {}).methodFigure || '').replace(/[$,\s]/g, ''), n = /^\d+$/.test(t) ? +t : 0; return (wayOf(k) || {}).fig && n >= 10000 && n <= 1e8 ? n : 0; };   // "620.000" or "620" is a slip, never $620
  const wayItems = s => WAY_LIST.map(w => { const n = s && s.method === w.key ? wayFigure(s, w.key) : 0; return { key: w.key, name: w.name + (n ? ' ' + dollars(n) : ''), how: w.what, suits: '', know: w.more }; });
  // the card itself. A draft written before look 18 holds the old five: it takes these words, and its own method as the one picked. Drawn shut
  // (disabled): sell-ui.js opens it for the sellers, and for Tim when he presents
  function waysCard(sec, head, line) {
    const own = (sec.items || []).some(m => m && m.key === 'over') ? sec.items : wayItems(null), at = k => own.find(m => m && m.key === k), on = wayOf(sec.rec) ? sec.rec : '';
    return '<div class="apv-card apv-mcard apv-ways" data-ways data-way-set="' + esc(on) + '"><h3 class="apv-h3">' + esc(head || WAYS_HEADING) + '</h3>' + (line ? '<p class="apv-note">' + inline(line) + '</p>' : '')
      + '<div role="radiogroup" aria-label="' + esc(head || WAYS_HEADING) + '">' + WAYS.map(g => { const L = g.items.map(w => at(w.key)).filter(Boolean); return L.length ? '<p class="apv-way-g">' + esc(g.name) + '</p>' + L.map(m =>
        '<label class="apv-way' + (m.key === on ? ' on' : '') + '" data-way="' + esc(m.key) + '"><input type="radio" name="apvWay" value="' + esc(m.key) + '" data-nodirty data-apv-nav disabled' + (m.key === on ? ' checked' : '') + '><span><strong>' + esc(m.name) + '</strong><span class="apv-way-s">' + esc(m.how) + '<span class="apv-way-m"> ' + esc(m.know) + '</span></span></span></label>').join('') : ''; }).join('')
      + '</div><p class="apv-way-n no-print" data-way-note role="status"></p></div>';
  }
  const methodOf = k => METHODS.find(m => m.key === k) || METHODS[0];
  // campaign lengths: the buyer-visit curve for each (about 80% of buyers in the first wave)
  const CAMPAIGNS = {
    standard: { label: 'Standard home', unit: 'Week', bars: [35, 25, 15, 5], mark: 3,
      caption: 'About 80% of the buyers who will look at your home come in the first wave, in the first three to four weeks. After that it is a trickle, so the campaign is built around those first weeks.' },
    larger: { label: 'Larger or high-end home', unit: 'Week', bars: [20, 16, 13, 11, 8, 6, 4, 2], mark: 6,
      caption: 'Larger and high-end homes draw fewer buyers over a longer curve: about 80% of them come in the first six to eight weeks.' },
    land: { label: 'Section or bare land', unit: 'Month', bars: [25, 18, 13, 10, 8, 6], mark: 5,
      caption: 'Sections and bare land are a long game: at present it takes about six months to reach 80% of buyers. Banks lend against more than bare land, so a building platform, services, plans, consents and a builder lined up add certainty and value.' },
  };
  const MAX_WEEKS = 26;
  // any number of weeks: a falling curve over that many weeks that adds up to 80
  function weeksBars(n) {
    n = Math.max(1, Math.min(MAX_WEEKS, Math.round(+n) || 1));
    if (n === 1) return [80];
    const r = 0.75, w = Array.from({ length: n }, (_, i) => Math.pow(r, i)), tot = w.reduce((s, x) => s + x, 0);
    const b = w.map(x => Math.max(1, Math.round(x / tot * 80)));
    b[0] += 80 - b.reduce((s, x) => s + x, 0);   // the rounding lands on the first week
    return b;
  }
  function campaignOf(c) {
    const k = (c && c.kind) || 'standard';
    if (k === 'weeks') { const n = Math.max(1, Math.min(MAX_WEEKS, Math.round(+(c && c.weeks)) || 1)); return { kind: k, unit: 'Week', bars: weeksBars(n), mark: Math.max(1, Math.min(n, Math.round(n * 0.75))), n,
      caption: 'About 80% of the buyers who will look come in the first ' + (n === 1 ? 'week' : n + ' weeks') + ', most of them early. After that it is a trickle.' }; }
    const d = CAMPAIGNS[k] || CAMPAIGNS.standard; return Object.assign({ kind: CAMPAIGNS[k] ? k : 'standard', n: d.bars.length }, d);
  }
  const ORD = ['first', 'second', 'third', 'fourth', 'fifth', 'sixth'];
  // when the sale closes, in words: after the third open home on a standard home, otherwise by week or month
  const closeWords = cp => cp.kind === 'standard' ? 'after the ' + ORD[cp.mark - 1] + ' open home' : 'in ' + cp.unit.toLowerCase() + ' ' + cp.mark;
  // the buyer-visit chart for a campaign and method: the marker and its label follow the method (negotiation has no closing day)
  function waveFor(c, methodKey) {
    const cp = campaignOf(c), m = methodKey ? methodOf(methodKey) : { mark: '' }, mk = m.mark ? cp.mark : 0;   // no method (look 18): the visits alone
    return { type: 'campaign', title: 'Most buyers come early', subtitle: mk ? '{{early}}% of interested buyers visit by ' + cp.unit.toLowerCase() + ' ' + mk : 'About 80% of interested buyers visit in the first ' + (cp.bars.length === 1 ? cp.unit.toLowerCase() : cp.bars.length + ' ' + cp.unit.toLowerCase() + 's'),
      bars: cp.bars.map((p, i) => ({ label: cp.unit + ' ' + (i + 1), pct: p })), marker: mk, markerLabel: mk ? m.mark + ' ' + closeWords(cp) : '',
      trickle: 'then a trickle', tail: cp.unit + ' ' + (cp.bars.length + 1) + ' on', caption: cp.caption };
  }
  // the weeks ahead (look 16): no dates, each line starting with when it happens; "Week 1" is the first week on the market, as on the chart above it
  const WEEKS_HEADING = 'The weeks ahead', WEEKS_NOTE = 'Tim will add dates once you\'ve talked them through.';
  const capital = t => t.charAt(0).toUpperCase() + t.slice(1);
  function stepsFor(c, methodKey) {
    const cp = campaignOf(c), m = methodKey ? methodOf(methodKey) : { mark: '' }, when = closeWords(cp), u = cp.unit, last = Math.max(1, m.mark ? cp.mark : cp.bars.length), at = capital(when);
    const first = ['Before it goes live: prepare the home, then photos', u + ' 1: your listing goes live, then the first open home'].concat(last > 1 ? [(last === 2 ? u + ' 2' : u + 's 2 to ' + last) + ': open homes, and offers welcomed'] : []);
    const end = {
      deadline: [at + ': offers are due, and you choose the one that suits you best, or none'],
      tender: [at + ': tenders close, and you choose the one that suits you best, or none'],
      auction: ['Before auction day: buyers arrange their finance and reports', at + ': auction day. Once bidding passes your reserve, the highest bid buys'],
      eoi: [at + ': expressions of interest close, then we firm up the price and terms with the buyers who suit you best'],
      negotiation: ['Any time: every offer is brought to you, and you accept, counter or decline it'],
    }[m.key] || [];
    return { type: 'list', ordered: true, items: first.concat(end) };
  }
  function methodSentence(c, methodKey) {
    const cp = campaignOf(c), when = closeWords(cp);
    return {
      deadline: 'A deadline sale is recommended, with offers due ' + when + ', once the first wave of buyers has been through.',
      tender: 'A tender is recommended, closing ' + when + ', once the first wave of buyers has been through.',
      auction: 'An auction is recommended ' + when + ', while the first wave of buyers is at its strongest.',
      eoi: 'Expressions of interest are recommended, closing ' + when + ', so we can work with the best of the buyers on the terms.',
      negotiation: 'Selling by negotiation is recommended, so buyers can make offers as soon as they are ready.',
    }[methodOf(methodKey).key];
  }
  // a draft written before look 18, drawn (and sealed) at 18: its chart without the method's marker, its weeks without the method's own step, and
  // no sentence but one Tim wrote himself
  const plainWave = s => { const L = s.bars || [], u = String((L[0] || {}).label || 'Week 1').replace(/ \d+$/, '').toLowerCase(); return +s.marker ? Object.assign({}, s, { marker: 0, markerLabel: '', subtitle: 'About 80% of interested buyers visit in the first ' + (L.length === 1 ? u : L.length + ' ' + u + 's') }) : s; };
  const METHOD_STEP = /^(before auction day: buyers arrange|any time: every offer is brought)|: (offers are due, and you choose|tenders close, and you choose|auction day\. once bidding|expressions of interest close, then)/i;
  const AUTO_METHOD = /^(a deadline sale is recommended, with offers due .+, once the first wave of buyers has been through|a tender is recommended, closing .+, once the first wave of buyers has been through|an auction is recommended .+, while the first wave of buyers is at its strongest|expressions of interest are recommended, closing .+, so we can work with the best of the buyers on the terms|selling by negotiation is recommended, so buyers can make offers as soon as they are ready)\.$/i;
  // where Tim lives is mentioned only on Pine Hill, Liberton and Dalmore appraisals (Tim, 24 November 2026)
  const HILL = ['pine hill', 'liberton', 'dalmore'];
  const isHill = s => HILL.includes(String(s || '').toLowerCase().replace(/[^a-z ]/g, ' ').replace(/\s+/g, ' ').trim());
  const DALMORE_LINE = 'He lives in Dalmore and knows the buyers who look here, and his sales in Pine Hill, Liberton and Dalmore consistently run well above the local median.';
  const HEAD_AND_SHOULDERS = 'Interview as many agents as you like: Tim stands head and shoulders above the rest for his personal service, his strength as a negotiator, and his knack for winning almost anyone over.';
  // the suburb from an address: the part after the street, without the city or postcode ("7 Sample Street, Liberton, Dunedin 9010" is Liberton)
  function suburbOf(address) {
    const parts = String(address || '').split(',').map(s => s.replace(/\b\d{4}\b/g, '').replace(/\s+/g, ' ').trim()).filter(Boolean);
    const rest = parts.slice(1).filter(s => !/^(dunedin|new zealand|nz|otago)$/i.test(s));
    if (rest[0]) return rest[0];
    // 048 (the review of dd83f29): an address typed without commas ("9 Hilltop Road Dalmore Dunedin") still names its suburb when it
    // ends in one of the Pine Hill suburbs (never a street: "12 Pine Hill Road" ends in Road)
    const tail = String(address || '').replace(/\b\d{4}\b/g, ' ').replace(/[,\s]+/g, ' ').trim().replace(/(\s+(dunedin|new zealand|nz|otago))+$/i, '').trim();
    const m = /(?:^|\s)(pine hill|liberton|dalmore)$/i.exec(tail);
    return m && tail.length > m[0].length ? HILL_NAMES[m[1].toLowerCase()] : '';
  }
  const HILL_NAMES = { 'pine hill': 'Pine Hill', liberton: 'Liberton', dalmore: 'Dalmore' };
  // the headings about the seller and the recommendation, not about Tim (Tim, 30 November 2026). An appraisal written before keeps
  // "How I would sell it" in its sections; while it is a live, unsent appraisal it is drawn with the new words (RENAMED), and Send
  // seals the new words (043 appraisal_snapshot_build maps the same heading and marks the copy look 2). A copy sealed before 043 (no
  // look 2: the page sets rec.oldLook for it, on the vendor's page and Tim's look at what was sent) is drawn exactly as it was sealed,
  // its old headings included (the review of 64b8c24), and so is a hand-loaded appraisal (no set-up: Tim's own wording).
  // OLD_HEADINGS: the headings the drawing itself wrote before, kept for those copies.
  const OLD_HEADINGS = { buyers: 'The buyers I have in mind' };
  // the look being drawn: LOOK (8) for a live appraisal and a copy sealed from 047 on; a copy sealed before is drawn as it was sealed:
  // 1 (before 043: the old headings, the slow header), 2 (043: the new headings, the slow header), 3 (044: clips as supplied, and the
  // price evidence as numbered dots along one price line, with no range)
  // 4 (045: the scatter, and the words before 1 December 2026, OLD_WORDS) or 5 (046: no "Before you sell", and two ranges as two
  // piles of the same size) or 6 (047: no Key documents) or 7 (049: the closing line, not the closing panel) or 8 (050: no library documents)
  // or 9 (051/052) or 10 (053: the earlier closing blurb; homes on the market in one mixed list with All / Sold / On the market)
  // 11 (065, for-sale homes, December 2026): "Recent sales" then "For sale now", numbered straight through; a for-sale card shows its
  // marketing method and days on the market, fixed at sealing (a copy sealed at 11 has no tag of where their home sits)
  // 12 (066, the comparison scale, December 2026): a comparable whose comparison is shown and that carries Tim's step (compare_step)
  // has one more pill, from "This home has a clear edge" to "Yours has a clear edge" (EDGE_TAGS)
  // 13 (089, December 2026): the price evidence graph draws every other home sold in the suburb in the past year as a small pale dot, and
  // keeps a numbered dot within 37 days of its true date
  // 14 (098, Your campaign, December 2026): the closing panel's standard button is "Let's plan your campaign", and the page puts the
  // questions beside the part each is about. A copy sealed at 13 or below keeps its button, which opens the questions one at a time
  // 15 (117, tenure, December 2026): the comparison table's last row says how each home is owned, each a tap for one line about it, with "Yours is
  // freehold" where theirs is and this one isn't. A copy sealed at 14 or below has no such row
  // 18 (120, the way of selling, December 2026): the sellers pick how they'd like to sell from WAYS, and nothing is marked recommended. The buyer-visit
  // chart and the weeks ahead read the same whichever they pick. A copy sealed at 17 or below keeps its recommended method and its five folds
  // 19 (127, how a page ends, December 2026): the last thing on a page is the next step, so the key documents come above it, as one quiet list, and page one's
  // button says "Customising Your Campaign". A copy sealed at 18 or below keeps its order, its boxes and its button
  // 20 (128, the questions between the pages, 31 December 2026): the price has its own page, straight after the comparables, and every question pops up from
  // the button to the next page (asks-ui.js puts them on the page: none is in the drawing). A copy sealed at 19 or below keeps the price on page one
  const LOOK = 21;
  let OLD_LOOK = LOOK;
  const SELL_HEADING = 'Your campaign', SELL_HEADING_OLD = 'Recommended marketing method', BUYERS_HEADING = 'Which buyers would be attracted to your property', PRICE_HEADING = 'The price estimate', PRICE_HEADING_OLD = 'The price opinion';
  const RENAMED = { 'how i would sell it': SELL_HEADING, 'recommended marketing method': SELL_HEADING };
  // "Before you sell" (047, Tim, 1 December 2026): recommendations to improve or present the home, drawn directly above the price. Each
  // has what to do, why it matters to buyers, a rough cost and who can do it (both optional), and a tag: "Your plan" (the seller raised
  // it) or "Recommended" (Tim's advice). About the seller and the recommendation: never "I" or "my".
  const PREP_HEADING = 'Before you sell', PREP_LEDE = 'A few things that would help buyers see your home at its best.';
  const PREP_TIE = 'The range below assumes this work is done.';
  const PREP_TAGS = { plan: 'Your plan', rec: 'Recommended' }, PREP_MAX = 12;
  // two ranges: the "as it is" estimate first, then with the work done (the names when Tim leaves one blank)
  const PAIR_NAMES = ['As it is', 'With the work done'];
  // the items as stored and drawn: what to do is required; the rest plain, trimmed text
  // text only, as 047's appraisal_section_clean keeps it (a number or anything else is left out)
  const oneLine = v => typeof v === 'string' ? v.replace(/\s+/g, ' ').trim() : '';
  const PREP_LEN = { what: 200, why: 600, cost: 80, who: 120 };
  const prepItems = list => (Array.isArray(list) ? list : []).filter(x => x && typeof x === 'object' && !Array.isArray(x) && oneLine(x.what))
    .map(x => ({ what: oneLine(x.what), why: oneLine(x.why), cost: oneLine(x.cost), who: oneLine(x.who), tag: x.tag === 'plan' ? 'plan' : 'rec' }));
  /* ───────── Key documents (049, Tim, 1 December 2026: "highly important from a compliance standpoint") ─────────
     A list of documents for the vendor, each with a title Tim can rename and a Download or Open button: the two Real Estate Authority
     guides (the same versioned files the agreement flow serves, assets/guides, listed in guides.json), Tim's sample agency agreement
     (the same file the agreement PDFs are built on), the marketing packages as a link, and any PDF from the property file or https link
     Tim adds. The REA guides can be moved, never removed. Kept with the set-up (setup.docs; none: the standard four) and written as one
     "docs" section; at Send each is frozen (049 ap_docs_seal): a standard PDF by its versioned file, a PDF on the file by its path. */
  const DOCS_HEADING = 'Key documents', DOCS_LEDE = 'Worth reading before you choose who sells your home. They open in a new tab, and they are yours to keep.';
  const DOC_STD = {
    rea_agency: { title: 'REA Agency Agreement Guide', file: 'guides/rea-agency-agreement-guide-2022-en.pdf', version: 'August 2022', guide: 'agency', locked: true },
    rea_sale: { title: 'REA Sale and Purchase Agreement Guide', file: 'guides/rea-sale-purchase-guide-2022-en.pdf', version: 'August 2022', guide: 'sale_purchase', locked: true },
    sample_agreement: { title: 'Sample agency agreement', file: 'agreement-v3.15-26102026.pdf' },
    packages: { title: 'Marketing packages', url: 'https://packages.dunnerstunner.co.nz' },
  };
  const DOC_STD_ORDER = ['rea_agency', 'rea_sale', 'sample_agreement', 'packages'];
  const DOCS_MAX = 20, DOC_TITLE_MAX = 120;
  const DOCS_LOCKED_NOTE = 'The two Real Estate Authority guides stay on every appraisal, because every seller must be given them. They can be moved, not removed.';
  const DOC_UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
  const docsDefault = () => DOC_STD_ORDER.map(k => ({ id: k, kind: 'std', std: k, title: DOC_STD[k].title }));
  // a list cleaned exactly as 049's ap_docs_items cleans it: each item's id, kind, title (1 to 120 characters; a standard document's own
  // title when blank) and what it points to; at most 20; no repeats; no list at all is the standard four; the REA guides put back on top
  function docsItems(list) {
    if (!Array.isArray(list)) return docsDefault();
    const o = [], ids = [];
    for (const it of list) {
      if (o.length >= DOCS_MAX) break;
      if (!it || typeof it !== 'object' || Array.isArray(it)) continue;
      const ttl = typeof it.title === 'string' ? it.title.replace(/\s+/g, ' ').trim() : '';
      if (ttl.length > DOC_TITLE_MAX) continue;
      let one = null;
      if (it.kind === 'std' && typeof it.std === 'string' && DOC_STD[it.std]) one = { id: it.std, kind: 'std', std: it.std, title: ttl || DOC_STD[it.std].title };
      else if (it.kind === 'file' && DOC_UUID.test(String(it.doc || '')) && ttl) one = { id: 'd-' + it.doc, kind: 'file', doc: it.doc, title: ttl };
      // 051: a document from Tim's standard documents library
      else if (it.kind === 'lib' && DOC_UUID.test(String(it.lib || '')) && ttl) one = { id: 'g-' + it.lib, kind: 'lib', lib: it.lib, title: ttl };
      else if (it.kind === 'link' && typeof it.url === 'string' && /^https:\/\/[^\s"'<>]+$/.test(it.url) && it.url.length <= 1000 && /^l-[a-z0-9]{4,20}$/.test(String(it.id || '')) && ttl) one = { id: it.id, kind: 'link', url: it.url, title: ttl };
      if (!one || ids.includes(one.id)) continue;
      ids.push(one.id); o.push(one);
    }
    if (!ids.includes('rea_sale')) o.unshift({ id: 'rea_sale', kind: 'std', std: 'rea_sale', title: DOC_STD.rea_sale.title });
    if (!ids.includes('rea_agency')) o.unshift({ id: 'rea_agency', kind: 'std', std: 'rea_agency', title: DOC_STD.rea_agency.title });
    return o;
  }
  const docsOf = s => docsItems(s && s.docs);
  const docLinkId = () => 'l-' + Math.random().toString(36).slice(2, 10).replace(/[^a-z0-9]/g, 'x').padEnd(8, 'x');
  // checks Tim's list before saving; returns a problem in plain words, or ''
  function docsProblem(list) {
    const L = Array.isArray(list) ? list : [];
    if (L.length > DOCS_MAX) return 'Key documents holds up to ' + DOCS_MAX + ' documents.';
    for (const it of L) {
      const t = String((it && it.title) || '').replace(/\s+/g, ' ').trim();
      if (!t && it && it.kind !== 'std') return 'Give each document a title.';
      if (t.length > DOC_TITLE_MAX) return 'Keep each document\'s title under ' + DOC_TITLE_MAX + ' characters (' + t.slice(0, 30) + '...).';
      if (it && it.kind === 'link' && !/^https:\/\/[^\s"'<>]+$/.test(String(it.url || ''))) return 'A link must start with https:// (' + String(it.url || '').slice(0, 40) + ').';
      const w = wordingProblem(t); if (w) return w;
      if (/\{\{reach\}\}/.test(t)) return 'A document\'s title can\'t hold {{reach}}.';
      if (contactProblem(t)) return 'A document\'s title can\'t hold a link, a phone number or an email (' + t.slice(0, 40) + ').';
    }
    return '';
  }
  // the date and time a vendor opened a document, as Tim reads it: "2 Dec, 3:10pm"
  function openedAt(t) {
    const d = new Date(t); if (isNaN(d)) return '';
    const day = d.toLocaleDateString('en-NZ', { day: 'numeric', month: 'short', timeZone: 'Pacific/Auckland' });
    const tm = d.toLocaleTimeString('en-NZ', { hour: 'numeric', minute: '2-digit', hour12: true, timeZone: 'Pacific/Auckland' }).replace(/\s/g, '').replace(/\./g, '').toLowerCase();
    return day + ', ' + tm;
  }
  /* ───────── The closing panel (050, Tim, 1 December 2026): his "When you're ready" page, at the end of the appraisal ─────────
     The heading, a blurb, the price range (both, named, when there are two), three tiles (sale method, proposed start, marketing
     expenses; one with nothing in it is left out), the button that opens Your priorities, and a sign-off. No fee, rate or commission figure
     ever appears: the blurb may talk about the fee in words only. Tim edits the words (set-up and templates: setup.closer); the set-up
     writes them into one "closer" section, last. A copy sealed before (look 7 or earlier) keeps its closing line. */
  const CLOSER = {
    heading: 'When you\'re ready, so is Tim',
    feeBlurb: 'Once you are ready to sign with an agent, we\'ll sit down with everyone who\'s deciding, go through the agreement, including the exact costs, and settle it in writing that day.',
    button: 'Let\'s talk about next steps',
    signoff: '',
  };
  // look 20 (Tim, 1 January 2027: "Nothing more"): the card is its heading, its words and the button. The range, the marketing expenses and this standard sign-off are
  // for looks 8 to 19 (Send still stores the sign-off). A start date he sets, or a sign-off he writes himself, still shows
  const CLOSER_SIGNOFF_19 = 'Looking forward to working with you';
  // 053 (Tim, 2 December 2026): the softer standard blurb above is look 10. A copy sealed at look 8 or 9 draws the earlier standard blurb
  // where it holds none, and keeps whatever words it holds. A live set-up holding the earlier standard blurb word for word draws (and
  // seals, 053 appraisal_snapshot_build) the new one; Tim's own words are always kept. The database's ap_blurb_old/ap_blurb_new match.
  const CLOSER_BLURB_OLD = 'Until you\'ve decided who you want representing you, the fee can wait. The right agent is the one you feel confident will get you the best result, and that matters far more than who quotes the lowest number. The way an agent negotiates their own fee says a lot about how they\'ll negotiate your price. When you\'ve made your choice, we\'ll sit down together and agree on a fee that suits your situation. Because this is an important decision, it\'s made with all owners present and confirmed in writing.';
  // look 17 (119): page two now ends with a request for a fee discussion, so the standard blurb says how that works. The one from look 10 to look 16;
  // the database's ap_blurb_new and ap_blurb_17 match. The standard button is stored as it was, and drawn as FEE_BUTTON: no fee word is sealed but in the blurb
  const CLOSER_BLURB_10 = 'Until you\'ve decided who you\'d like to represent you, the fee can wait. The right agent is the one you trust to get you the best result, and that matters far more than who quotes the lowest number. When you\'re ready to list, we\'ll sit down together and talk it through properly. It\'s an important decision, so it\'s made with all owners present and confirmed in writing.', FEE_BUTTON_19 = 'Request a fee discussion';
  // look 20 (Tim, 1 January 2027: it "should read more about signing up/agreeing, rather than focussing on the fee", then "good with those words"): the one above is for looks 17 to 19
  const FEE_BUTTON = 'I\'m ready to go through the agreement';
  // look 20 (Tim, 1 January 2027, his own words): the standard blurb above. This is the one from look 17 to look 19: Send still stores it for a panel with no words
  // of its own (the database's ap_blurb_17), and from look 20 it is drawn as the one above
  const CLOSER_BLURB_17 = 'You\'re welcome to ask about my fee. Once you\'re ready to choose an agent, we\'ll sit down with everyone who\'s deciding, go through it properly and settle it that day, in writing. You\'re welcome to get legal advice first.';
  // look 16: "Let's plan your campaign" is now the button from page one to page two, so the closing panel's own standard button says what it opens.
  // The database's ap_closer_button_new and ap_closer_button_16 match
  const CLOSER_BUTTON_14 = 'Let\'s plan your campaign';
  const CLOSER_BUTTON_OLD = 'You\'re my preferred agent, let\'s talk';   // 098: the standard button to look 13 (the database's ap_closer_button_old)
  const oneSp = t => String(t == null ? '' : t).replace(/\s+/g, ' ').trim();
  const CLOSER_LEN = { heading: 120, feeBlurb: 1500, button: 60, signoff: 120 };
  // the words to write: Tim's own, anything blank or too long as the standard words
  function closerOf(s) {
    const c = s && s.closer && typeof s.closer === 'object' && !Array.isArray(s.closer) ? s.closer : {}, o = {};
    Object.keys(CLOSER).forEach(k => { const t = typeof c[k] === 'string' ? (k === 'feeBlurb' ? c[k].trim() : c[k].replace(/\s+/g, ' ').trim()) : ''; o[k] = t && t.length <= CLOSER_LEN[k] ? t : CLOSER[k]; });
    // 053: the standard blurb as it was at the look being drawn: a sealed look 8 or 9 copy keeps the earlier one; anything newer takes the
    // softer one in place of the earlier standard words
    if (OLD_LOOK < 10) { if (!(typeof c.feeBlurb === 'string' && c.feeBlurb.trim() && c.feeBlurb.trim().length <= CLOSER_LEN.feeBlurb)) o.feeBlurb = CLOSER_BLURB_OLD; }
    else if (OLD_LOOK < 17) { const b = oneSp(typeof c.feeBlurb === 'string' ? c.feeBlurb : ''); if (!b || String(c.feeBlurb).trim().length > CLOSER_LEN.feeBlurb || b === CLOSER_BLURB_OLD) o.feeBlurb = CLOSER_BLURB_10; }
    else if (OLD_LOOK < 20) { const b = oneSp(typeof c.feeBlurb === 'string' ? c.feeBlurb : ''); if (!b || String(c.feeBlurb).trim().length > CLOSER_LEN.feeBlurb || [CLOSER_BLURB_OLD, CLOSER_BLURB_10].includes(b)) o.feeBlurb = CLOSER_BLURB_17; }
    else if ([CLOSER_BLURB_OLD, CLOSER_BLURB_10, CLOSER_BLURB_17].includes(oneSp(o.feeBlurb))) o.feeBlurb = CLOSER.feeBlurb;
    if (OLD_LOOK < 20) o.signoff = o.signoff || CLOSER_SIGNOFF_19; else if (o.signoff === CLOSER_SIGNOFF_19) o.signoff = '';
    // 098 and look 16: the same for the button
    const t0 = oneSp(typeof c.button === 'string' ? c.button : '');
    if (OLD_LOOK < 14) { const t = oneSp(typeof c.button === 'string' ? c.button : ''); if (!t || t.length > CLOSER_LEN.button) o.button = CLOSER_BUTTON_OLD; }
    else if (OLD_LOOK < 16) { if (!t0 || t0.length > CLOSER_LEN.button || o.button === CLOSER_BUTTON_OLD) o.button = CLOSER_BUTTON_14; }
    else if (o.button === CLOSER_BUTTON_OLD || o.button === CLOSER_BUTTON_14) o.button = CLOSER.button;
    return o;
  }
  const ISO_DAY = /^\d{4}-\d{2}-\d{2}$/;
  function closerProblem(s) {
    const c = s && s.closer && typeof s.closer === 'object' ? s.closer : {};
    for (const k of Object.keys(CLOSER)) { const t = String(c[k] == null ? '' : c[k]).trim(); if (t.length > CLOSER_LEN[k]) return 'Some of the closing panel\'s words are too long. Keep the heading under 120 characters, the button under 60, the sign-off under 120 and the blurb under 1,500.';
      if (/\{\{reach\}\}/.test(t)) return 'The closing panel can\'t hold {{reach}}.'; if (contactProblem(t)) return 'The closing panel\'s words can\'t hold a link, a phone number or an email.';
      const w = k === 'feeBlurb' ? (BANNED[0].test(t) ? wordingProblem(t) : '') || figureProblem(t) : wordingProblem(t); if (w) return w; }
    if (s && s.startDate != null && s.startDate !== '' && !ISO_DAY.test(String(s.startDate))) return 'Choose the proposed start date from the calendar, or leave it blank.';
    const P = s && s.priorities; if (P && typeof P === 'object') {
      const texts = [P.title, P.thanks].concat(...(Array.isArray(P.qs) ? P.qs : []).map(q => q && typeof q === 'object' ? [q.text, q.help, q.tick].concat(Array.isArray(q.choices) ? q.choices : []) : []));
      for (const t of texts) { const w = wordingProblem(t); if (w) return 'Your priorities: ' + w; if (contactProblem(t)) return 'Your priorities can\'t hold a link, a phone number or an email (' + String(t).slice(0, 40) + ').'; }
      if (contactProblem(P.feePreamble)) return 'Your priorities can\'t hold a link, a phone number or an email.';
      const fp = (BANNED[0].test(String(P.feePreamble || '')) ? wordingProblem(P.feePreamble) : '') || figureProblem(P.feePreamble); if (fp) return fp;
      if (Array.isArray(P.qs) && P.qs.some(q => q && typeof q === 'object' && !String(q.text || '').trim())) return 'Each question in Your priorities needs its wording.';
      if (Array.isArray(P.qs) && P.qs.some(q => q && q.type === 'choice' && (q.choices || []).filter(c => String(c || '').trim()).length < 2)) return 'A question with tap choices needs at least two choices.';
    }
    return '';
  }
  // the panel, drawn from look 8. The tiles read what the appraisal already holds: the recommended method, the proposed start date if Tim
  // set one, and the recommended plan's price. The button opens Your priorities (the page wires it: the vendor's answers are never part
  // of the sealed copy).
  const dayWords = d => { const x = new Date(String(d) + 'T12:00:00'); return isNaN(x) ? '' : x.toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' }); };
  function closerSection(sec, f, all) {
    if (OLD_LOOK < 8) return '';
    const w = closerOf({ closer: sec });
    const rs = ((f && f.ranges) || []).filter(r => r && r.low > 0 && r.high > 0);
    const range = rs.length && OLD_LOOK < 20 ? '<div class="apv-cp-range">' + rs.map(r => '<p class="apv-cp-r">' + (rs.length > 1 ? '<span class="apv-cp-rn">' + esc(r.option || '') + '</span>' : '<span class="apv-cp-rn">The appraisal range</span>') + '<strong translate="no">' + esc(fmtRange(r)) + '</strong></p>').join('') + '</div>' : '';
    const m = OLD_LOOK < 18 && f && f.method && f.method.name ? String(f.method.name) : '';   // look 18: theirs to pick, above
    const pl = (all || []).filter(x => x && x.type === 'plans').map(x => (x.items || []).find(i => i && i.rec)).find(Boolean);
    const tiles = [m ? ['Sale method', m, ''] : null, sec.start && ISO_DAY.test(sec.start) && dayWords(sec.start) ? ['Proposed start', dayWords(sec.start), ''] : null,
      OLD_LOOK < 20 && pl && +pl.price > 0 ? ['Marketing expenses', dollars(pl.price), (pl.name ? pl.name + ', ' : '') + 'incl. GST'] : null].filter(Boolean);
    const blurb = String(w.feeBlurb || '').split(/\n\s*\n/).map(x => x.replace(/\s+/g, ' ').trim()).filter(Boolean);
    return '<section class="apv-cp"><h2>' + esc(w.heading) + '</h2>' + blurb.map(x => '<p class="apv-cp-blurb">' + esc(x) + '</p>').join('') + range
      + (tiles.length ? '<ul class="apv-cp-tiles">' + tiles.map(t => '<li class="apv-cp-tile"><span class="apv-cp-tl">' + esc(t[0]) + '</span><strong>' + esc(t[1]) + '</strong>' + (t[2] ? '<span class="apv-cp-ts">' + esc(t[2]) + '</span>' : '') + '</li>').join('') + '</ul>' : '')
      + '<p class="apv-cp-act no-print"><button type="button" class="apv-cp-btn" data-apv-nav data-pri-open' + (OLD_LOOK >= 17 ? ' data-fee-ask' : '') + '>' + esc(OLD_LOOK >= 17 && w.button === CLOSER.button ? OLD_LOOK >= 20 ? FEE_BUTTON : FEE_BUTTON_19 : w.button) + '</button></p>'
      + (w.signoff ? '<p class="apv-cp-sign">' + esc(w.signoff) + '</p>' : '') + '</section>';
  }
  // the wording about the seller and the recommendation, not about Tim (Tim, 1 December 2026: "1-11 suggestions are good. 12, keep
  // 'My job is...'"). From look 5 (046) the set-up writes the new words. An appraisal written before keeps the old words in its sections
  // and fields: while it is live and unsent it is drawn with the new words (REWORDED, REMETHOD), and Send seals the new words (046
  // appraisal_snapshot_build maps exactly the same text and marks the copy look 5). A copy sealed at look 4 or earlier draws every old
  // phrase exactly as sealed, and so does a hand-loaded appraisal's own stored wording (no set-up: Tim's own words).
  // REWORDED: stored text the set-up wrote, matched with spaces round it and case ignored, by section type (heading text, para text,
  // list item, the mockup's stored label)
  const REWORDED = {
    heading: { 'my opinion of price': PRICE_HEADING, 'the price opinion': PRICE_HEADING },   // the second: Tim, 1 January 2027, from look 20
    para: { 'whichever way you choose, you should know how each one works. my recommendation is marked.': 'Whichever way you choose, you should know how each one works. The recommended method is marked.' },
    item: { 'offers any time: i bring every one to you': 'Offers any time: every one is brought to you' },
    label: { 'a mockup of how your listing could look, to show you how i would present your home. it is not live, and nothing has been advertised.': 'A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.' },
  };
  // REMETHOD: the recommended method's sentence exactly as the set-up wrote it (methodSentence), the rest of the sentence kept. Tim's own
  // sentence is never changed. 046 uses the same patterns.
  const WHEN = '(?:after the [a-z]+ open home|in (?:week|month) [0-9]+)';
  const REMETHOD = [
    [new RegExp('^I\'d recommend a deadline sale, (with offers due ' + WHEN + ', once the first wave of buyers has been through\\.)$'), 'A deadline sale is recommended, '],
    [new RegExp('^I\'d recommend a tender, (closing ' + WHEN + ', once the first wave of buyers has been through\\.)$'), 'A tender is recommended, '],
    [new RegExp('^I\'d recommend an auction (' + WHEN + ', while the first wave of buyers is at its strongest\\.)$'), 'An auction is recommended '],
    [new RegExp('^I\'d recommend expressions of interest, (closing ' + WHEN + ', so we can work with the best of the buyers on the terms\\.)$'), 'Expressions of interest are recommended, '],
    [/^I'd recommend selling by negotiation, (so buyers can make offers as soon as they are ready\.)$/, 'Selling by negotiation is recommended, '],
  ];
  const remethod = t => { const x = String(t == null ? '' : t).trim(); for (const [re, to] of REMETHOD) { const m = re.exec(x); if (m) return to + m[1]; } return t; };
  const reKey = t => String(t || '').trim().toLowerCase();
  // the stored words a live (or look 5) appraisal written from its set-up draws, as 046 seals them
  function reword(s) {
    if (!s || typeof s !== 'object') return s;
    if (s.type === 'heading' && REWORDED.heading[reKey(s.text)]) return Object.assign({}, s, { text: REWORDED.heading[reKey(s.text)] });
    if (s.type === 'para' && REWORDED.para[reKey(s.text)]) return Object.assign({}, s, { text: REWORDED.para[reKey(s.text)] });
    if (s.type === 'list' && Array.isArray(s.items) && s.items.some(x => typeof x === 'string' && REWORDED.item[reKey(x)])) return Object.assign({}, s, { items: s.items.map(x => typeof x === 'string' && REWORDED.item[reKey(x)] ? REWORDED.item[reKey(x)] : x) });
    if (s.type === 'home' && typeof s.label === 'string' && REWORDED.label[reKey(s.label)]) return Object.assign({}, s, { label: REWORDED.label[reKey(s.label)] });
    return s;
  }
  const DEFAULT_NOTE = 'Thank you for having me through your home, and for telling me what matters to you. This is my appraisal: where I think buyers will land, how I would sell it, and the marketing I would suggest.\n\nAny questions at all, {{reach}}.';
  // the marketing plans from the shared catalogue (catalogue.js: PACKAGES and ITEMS), Tim's pick first and marked
  // off (048, a template's choice): the plans not offered on this appraisal; the recommended one is always offered
  // book: which price list (catalogue.js) the prices come from
  // from list 3 a package is named with its price without the LIM, and the LIM isn't in its list. band: the home's Trade Me price, which what it holds can follow
  function plansFor(pick, cat, off, book, band) {
    const P = (cat && cat.PACKAGES) || {}, I = (cat && cat.ITEMS) || {}, hide = Array.isArray(off) ? off.map(String) : [];
    const itemName = (k, q) => { const i = k === 'TM' ? { name: 'Trade Me Platinum listing' } : I[k]; return i ? i.name + (q > 1 ? ' × ' + q : '') : ''; };
    const list = Object.keys(P).map(k => ({ key: k, name: P[k].name, price: book && typeof APL !== 'undefined' && APL.packPrice(k, book) || P[k].price, tagline: P[k].tagline, items: Object.entries(book && typeof APL !== 'undefined' ? APL.holds(k, band, book) : P[k].items || {}).filter(([i]) => i !== 'lim' || !(book && typeof APL !== 'undefined' && APL.boxed(book))).map(([i, q]) => itemName(i, q)).filter(Boolean), rec: k === pick }));
    list.push({ key: 'custom', name: 'Build your own', price: 0, tagline: 'We choose each part of the campaign together, item by item, from the same price list, so you pay only for what suits your home.', items: [], rec: pick === 'custom' });
    const shown = list.filter(x => x.rec || !hide.includes(x.key));
    const rec = shown.filter(x => x.rec), rest = shown.filter(x => !x.rec);
    return rec.concat(rest);
  }
  // what he recommends. planSel is one value, { plan, book, sel }: the package it belongs to, the price list it was chosen from, and his own ticks where he changed it
  // (Trade Me as TM, whose band is the home's). One that belongs to another package than the set-up's is no longer his choice, and isn't used
  function planPick(s) {
    const k = (s && s.plan) || null, o = s && s.planSel, mine = !!k && isObj(o) && o.plan === k, n = mine ? Math.floor(+o.book) : 0;
    const sel = mine && isObj(o.sel) ? Object.fromEntries(Object.entries(o.sel).filter(([x, q]) => /^[A-Za-z0-9_]{1,40}$/.test(x) && q >= 1 && q <= 99).map(([x, q]) => [x, Math.round(q)])) : {};
    return { plan: k, book: n >= 1 && n <= 99 ? n : null, sel: Object.keys(sel).length ? sel : null };
  }
  // the same at a price list: one chosen from an earlier list is brought on to it (a package stays that package; one with something taken out is a list of his own)
  function planFor(s, book) {
    const p = planPick(s), was = p.book || 1; if (!p.plan || typeof APL === 'undefined' || !book || was >= book || !p.sel) return Object.assign(p, { book: book || p.book });
    const t = APL.today(APL.recommended(p.plan, 'tm_mid', p.sel, was)), sel = APL.ticksOf(t); return { plan: t.base || 'custom', book, sel: Object.keys(sel).length ? sel : null };
  }
  // the price list this appraisal's packages are at. Sent: the one it was sent with. Not sent: today's, whenever it was written (Tim, 2 January 2027: new packages,
  // and Trade Me's own price went up, so an earlier price kept on a draft would be his to pay). His own page says what moved (planMoved). No number: before 1 January 2027
  function planBook(rec) {
    if (typeof APL === 'undefined') return undefined; const P = ((rec && rec.sections) || []).find(x => x && x.type === 'plans');
    return rec && rec.status === 'sent' && P ? P.book || 1 : APL.now();   // sent with no packages in it: nobody was shown a price, so it is as it was before it went
  }
  // what comes with every plan, at a price list (none given: today's)
  const incLine = (cat, book) => { const C = cat && cat.CATALOGUE && cat.CATALOGUE[0], b = book || (typeof APL !== 'undefined' ? APL.now() : 99); return C ? 'Every plan includes: ' + C.items.filter(i => !(i.from > b) && !(i.last < b)).map(i => i.name).join(', ') + '.' : ''; };
  // a draft's packages section at the price list it will be sent with, its own when nothing moves: prices, what each package holds, and what he recommends
  function plansAt(rec, s) {
    const bk = planBook(rec); if (!s || !bk || rec.status === 'sent' || s.book === bk) return s; const p = planFor(rec.setup, bk), cat = { PACKAGES: typeof PACKAGES !== 'undefined' ? PACKAGES : {}, ITEMS: typeof ITEMS !== 'undefined' ? ITEMS : {}, CATALOGUE: typeof CATALOGUE !== 'undefined' ? CATALOGUE : [] };
    const n = Object.assign({}, s, s.included && s.included === incLine(cat, s.book || 1) ? { included: incLine(cat, bk) } : {}, { book: bk, items: plansFor(p.plan, cat, (rec.setup || {}).plansOff, bk, APL.bandOf((rec.fields || {}).ranges)) }); if (p.sel) n.start = p.sel; else delete n.start; return n;
  }
  // what to save before such a draft is sent, so what is sealed is what was drawn: { setup, sections }, or null when it is at today's list already
  function planSave(rec) {
    const L = (rec && rec.sections) || [], sections = L.map(s => s && s.type === 'plans' ? plansAt(rec, s) : s); if (!sections.some((s, i) => s !== L[i])) return null;
    const p = planFor(rec.setup, planBook(rec)); return { sections, setup: Object.assign({}, rec.setup, p.plan ? { plan: p.plan, planSel: { plan: p.plan, book: p.book, sel: p.sel } } : {}) };
  }
  // a draft whose marketing he chose at an earlier price list: { was, now }, each with the LIM where Tim orders it, or null
  function planMoved(rec) {
    if (typeof APL === 'undefined' || !rec || rec.status === 'sent' || isShort(rec.setup) && !hasExtra(rec.setup, 'mkt')) return null; const s = rec.setup, p = planPick(s), P = ((rec.sections) || []).find(x => x && x.type === 'plans'), band = APL.bandOf((rec.fields || {}).ranges);
    const was = p.book || (P && p.plan && (P.items || []).some(i => i && i.rec && i.key === p.plan) ? P.book || 1 : 0); if (!was || was >= APL.now() || !p.plan || (p.plan === 'custom' && !p.sel)) return null;
    const n = planFor(s, APL.now()), a = APL.price(APL.recommended(p.plan, band, p.sel, was)).total, b = APL.price(APL.recommended(n.plan, band, n.sel, n.book)).total; return { was: a, now: b };
  }
  const longDate = d => { const x = d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d) : new Date(); return x.toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' }); };
  // checks Tim's set-up; returns a problem in plain words, or ''
  // o, for a basic appraisal only: { draft: it is only being kept, so how he saw the home and the sales can still be to come, sales: how many recent sales are shown }
  function checkSetup(s, ranges, o) {
    const rs = ranges || [];
    if (!rs.length) return 'Add a range for at least one part.';
    for (const r of rs) {
      if (!String(r.option || '').trim()) return 'Give each part a name, such as "Your home".';
      if (!(r.low > 0 && r.high > 0)) return 'Each range needs a low and a high figure (' + r.option + ').';
      if (r.low >= r.high) return 'The low figure must be below the high figure (' + r.option + ').';
    }
    if (isBasic(s)) return basicProblem(s, rs, o || {});
    const c = s.campaign || {};
    if (!['standard', 'larger', 'land', 'weeks'].includes(c.kind)) return 'Choose how long the campaign should be.';
    if (c.kind === 'weeks' && !(Math.round(+c.weeks) >= 1 && Math.round(+c.weeks) <= MAX_WEEKS)) return 'Choose a number of weeks from 1 to ' + MAX_WEEKS + '. For longer, choose sections and bare land.';
    if (!wayOf(s.method) && s.method !== OPEN) return 'Choose a way of selling, or leave it open.';
    if (String(s.methodFigure || '').trim() && (wayOf(s.method) || {}).fig && !wayFigure(s, s.method)) return 'The figure beside the way of selling needs to be one amount, such as 620,000.';
    if (s.basis && s.basis !== 'comparables') return 'Only comparables can be used for now.';
    if (!s.plan) return 'Choose the marketing plan you recommend.';
    return wordsCheck(s, rs);
  }
  // every word a set-up puts on their page, checked the same way whichever way it was begun
  function wordsCheck(s, rs) {
    // {{reach}} goes in paragraphs (the note, method text, price wording), never in a name or heading, where dropping it would leave
    // something odd
    if ([s.preparedFor].concat(rs.map(r => r.option)).some(t => /\{\{reach\}\}/.test(String(t || '')))) return REACH_HEADING;
    const off = reachOffProblem(Object.assign({}, s, { note: s.note == null ? DEFAULT_NOTE : s.note }), rs.map(r => r.option)); if (off) return off;
    // 047: each recommendation says what to do; its words are checked like the rest
    const pl = Array.isArray(s.prep) ? s.prep.filter(x => x && typeof x === 'object') : [];
    if (pl.some(x => !oneLine(x.what) && (oneLine(x.why) || oneLine(x.cost) || oneLine(x.who)))) return 'Each recommendation in Before you sell needs what to do.';
    if (pl.filter(x => oneLine(x.what)).length > PREP_MAX) return 'Before you sell holds up to ' + PREP_MAX + ' recommendations.';
    const long = pl.find(x => Object.keys(PREP_LEN).some(k => oneLine(x[k]).length > PREP_LEN[k]));
    if (long) return 'A recommendation in Before you sell is too long (' + oneLine(long.what).slice(0, 40) + '). Keep what to do under 200 characters, why under 600, the cost under 80 and who under 120.';
    if (pl.some(x => ['what', 'why', 'cost', 'who'].some(k => /\{\{reach\}\}/.test(String(x[k] || ''))))) return 'Before you sell can\'t hold {{reach}}. Write it out in words.';
    // 048: the headings and standard wording (a copy of the template's): {{reach}} never in a heading; the same wording rules
    const W = wordsOf(s), wp = wordsProblem(W); if (wp) return wp;
    const dp = docsProblem(s.docs); if (dp) return dp;
    const cp = closerProblem(s); if (cp) return cp;
    for (const t of [s.note, s.methodText, s.suburbLink, s.preparedFor, s.priceWording, W.methodsBlurb, W.closing].concat(rs.map(r => r.option), ...pl.map(x => [x.what, x.why, x.cost, x.who]), W.panel, ['price', 'sell', 'methods', 'plans', 'panelTitle'].map(k => W[k]))) { const w = wordingProblem(t); if (w) return w; }
    return '';
  }
  /* A basic appraisal (Tim, 30 December 2026, the quick listing): setup.basic. It is an ordinary appraisal that says only what the rules ask for: his opinion of the
     price, how he inspected the home, and the recent sales behind it, or why there are none. No campaign, way of selling, plan, or fee. The two lines are checked again
     by the database before it is sent (122, appraisal_views_basic), word for word */
  const isBasic = s => !!s && s.basic === true, INSPECTED = { person: 'Inspected in person.', video: 'Inspected by video link.' }, NO_SALES_HEADING = 'Comparable sales';
  const BASIC_NOTE = 'Thank you for asking me about selling your home. This is my written appraisal: where I think buyers will land today, and what that rests on.\n\nAny questions at all, {{reach}}.';
  const noSalesOf = s => oneLine((s || {}).noSales);
  function basicProblem(s, rs, o) {
    if (!o.draft && !INSPECTED[s.inspected]) return 'Say how you inspected the home first.';
    if (!o.draft && o.sales === 0 && !noSalesOf(s)) return 'Tick a recent sale, or say why there are no comparable sales.';
    if ([s.preparedFor, s.noSales].concat(rs.map(r => r.option)).some(t => /\{\{reach\}\}/.test(String(t || '')))) return REACH_HEADING;
    if (noSalesOf(s).length > 1000) return 'Keep why there are no comparable sales under 1,000 characters.';
    for (const t of [s.preparedFor, s.noSales, s.priceWording, wordsOf(s).price].concat(rs.map(r => r.option))) { const w = wordingProblem(t); if (w) return w; }
    const no = contactProblem(s.noSales) || docsProblem(s.docs); if (no || !extrasOf(s).length) return no || '';
    for (const k of extrasOf(s)) { const n = o.draft ? '' : extraNeeds(s, k); if (n) return extraName(k) + ' still needs ' + n + '.'; }
    const c = s.campaign || {}; if (hasExtra(s, 'how') && c.kind === 'weeks' && !(Math.round(+c.weeks) >= 1 && Math.round(+c.weeks) <= MAX_WEEKS)) return 'Choose a number of weeks from 1 to ' + MAX_WEEKS + '. For longer, choose sections and bare land.';
    if (hasExtra(s, 'how') && String(s.methodFigure || '').trim() && (wayOf(s.method) || {}).fig && !wayFigure(s, s.method)) return 'The figure beside the way of selling needs to be one amount, such as 620,000.';
    return wordsCheck(shortSetup(s), rs);
  }
  /* One short process for every home (Tim, 2 January 2027). Every appraisal starts as the short one above, and grows by what he adds: setup.extras, a list of the keys
     below, in the order sellers read them. What an extra says is in the set-up as it always was; only the ones on the list are written on their page. One begun before
     this has no list, and stays exactly as it was */
  const EXTRAS = [
    { page: 'Page one: where it sits in the market', items: [['note', 'What they told you, and your note', 2], ['head', 'Header photo or video', 1], ['prep', 'What to do before selling', 4]] },
    { page: 'Page two: what gets it seen', items: [['how', 'How it sells, and the weeks', 5], ['home', 'Their home as a listing', 6], ['buy', 'Buyers for this home', 6], ['mkt', 'Marketing', 6], ['rev', 'Your reviews', 6]] },
    { page: 'Page three: the finer details', items: [['ask', 'Questions for them', 0], ['up', 'Fee discussion and sign-up page', 7]] }];   // the number: the set-up step that holds its boxes
  const EXTRA_KEYS = EXTRAS.flatMap(g => g.items.map(x => x[0])), extraRow = k => EXTRAS.flatMap(g => g.items).find(x => x[0] === k) || [], extraName = k => extraRow(k)[1] || '', extraStep = k => extraRow(k)[2] || 0;
  const isShort = s => isBasic(s) && Array.isArray(s.extras), extrasOf = s => isShort(s) ? EXTRA_KEYS.filter(k => s.extras.includes(k)) : [], hasExtra = (s, k) => extrasOf(s).includes(k);
  // what one that is added can't be sent without, in his words, or ''. Never guessed: the weeks are asked every time
  const extraNeeds = (s, k) => k === 'how' ? !(s.campaign || {}).kind ? 'how long the campaign should be' : wayOf(s.method) || s.method === OPEN ? '' : 'the way of selling' : k === 'mkt' ? s.plan ? '' : 'the marketing you recommend' : '';
  // added, with nothing in it to show them yet: it isn't on their page, and never holds the appraisal up
  const extraEmpty = (s, k) => { const b = phaseB(Object.assign({}, s, { home: Object.assign({}, s.home, { on: true }) })).before, no = t => !b.some(x => x.type === t); return k === 'prep' ? !prepItems(s.prep).length : k === 'home' ? no('home') : k === 'buy' ? no('buyers') : false; };
  // his usual extras for a home: everything his template says, and nothing it has nothing for. tpl: the template's own set-up, for the two parts it switches on
  const usualExtras = (s, tpl) => EXTRA_KEYS.filter(k => k === 'home' ? !!((tpl || {}).home || {}).on : k === 'rev' ? !!((tpl || {}).reviews || {}).on : ['prep', 'buy'].includes(k) ? !extraEmpty(s, k) : true);
  // the list put into a set-up, with the switches the other screens read kept in step: a header only once one is added (until then 'own', with nothing of his: no default is drawn, here or in
  // the copy they are sent), and the mockup listing and reviews. The first thing added to one from before leaves the header it has where it is
  function putExtras(s, list) {
    const first = isBasic(s) && !isShort(s) && (s.header !== 'own' || !!(s.headerOpt || {}).asset), on = EXTRA_KEYS.filter(k => (list || []).includes(k) || (k === 'head' && first)), had = extrasOf(s).includes('head'), o = Object.assign({}, s, { extras: on });
    if (!on.includes('head')) o.header = 'own'; else if (first) o.header = s.header || 'claude'; else if (!had) o.header = (s.headerOpt || {}).asset && !(s.headerOpt || {}).clip ? 'own' : 'claude';
    o.home = Object.assign({}, s.home, { on: on.includes('home') }); o.reviews = Object.assign({}, s.reviews, { on: on.includes('rev') }); return o;
  }
  // the other way: the mockup listing or the reviews switched on or off on their own screen
  const extrasFrom = s => { const L = extrasOf(s).filter(k => k !== 'home' && k !== 'rev').concat((s.home || {}).on ? 'home' : [], (s.reviews || {}).on ? 'rev' : [], s.header === 'claude' ? 'head' : []); return EXTRA_KEYS.filter(k => L.includes(k)); };
  // which pages a short one has past the first, so the questions, the email and his own page say only what is there
  const shortPages = s => ({ two: ['how', 'home', 'buy', 'mkt', 'rev'].some(k => hasExtra(s, k) && !extraEmpty(s, k)), three: hasExtra(s, 'up'), all: !isBasic(s) || ['how', 'mkt', 'up'].every(k => hasExtra(s, k)) });
  // the set-up as far as their page goes: what belongs to an extra that isn't added is left out of it, never lost
  function shortSetup(s) {
    const h = k => hasExtra(s, k), o = Object.assign({}, s, { home: Object.assign({}, s.home, { on: h('home') }), reviews: { on: h('rev') } });
    if (!h('note')) { o.note = BASIC_NOTE; delete o.heard; delete o.intro; delete o.pvideo; } else if (o.note == null) o.note = DEFAULT_NOTE;
    if (!h('head')) { o.header = 'own'; o.headerOpt = {}; } if (!h('prep')) o.prep = []; if (!h('buy')) o.buyers = {};
    if (!h('how')) { delete o.campaign; delete o.methodText; delete o.methodFigure; } if (!h('up')) { delete o.closer; delete o.startDate; }
    return o;
  }
  const WORD_HEADS = ['price', 'sell', 'methods', 'plans', 'panelTitle'];
  function wordsProblem(W) {
    if (WORD_HEADS.some(k => /\{\{reach\}\}/.test(W[k]))) return REACH_HEADING;
    if (WORD_HEADS.some(k => W[k].length > WORD_LEN[k])) return 'A heading is too long. Keep each heading under 120 characters.';
    if (W.methodsBlurb.length > WORD_LEN.methodsBlurb || W.closing.length > WORD_LEN.closing || W.panel.some(x => x.length > WORD_LEN.panelLine) || W.panel.length > 6) return 'Some of the standard wording is too long. Keep each line under 600 characters, the closing under 1,500, and the panel to six paragraphs.';
    return '';
  }
  /* ───────── Appraisal templates (048, Tim, 1 December 2026) ─────────
     A template is a set-up record that is never sent: the sections and their order, the standard wording (the letter, headings,
     blurbs, price explanation, closing and the default "Before you sell" items), the marketing plans offered and the one recommended
     first, the header clip and whether the reviews show. A new appraisal's set-up starts as a copy of one; property facts, comparables,
     the price and the vendor's details never live in a template. The same set-up screens edit both. */
  // the blocks of an appraisal, in the order they are written today (the byline, the video address and the header are always first)
  const TPL_ORDER = ['letter', 'intro', 'heard', 'home', 'buyers', 'prep', 'price', 'sell', 'methods', 'plans', 'panel', 'reviews', 'closing', 'docs'];
  const TPL_BLOCKS = { letter: 'Your note to them', intro: 'Your video introduction', heard: 'What I heard from you', home: 'Their home as a mockup listing', buyers: 'The ideal buyers',
    prep: 'Before you sell', price: PRICE_HEADING, sell: 'Your campaign', methods: 'How they\'d like to sell', plans: 'Marketing plans', panel: 'Why Tim', reviews: 'Google reviews', closing: 'Extra paragraph before the closing panel (optional)', docs: 'Key documents' };
  // the blocks a template can switch off (the price is always there; the rest show only when they have something in them)
  const TPL_OFFABLE = ['sell', 'methods', 'plans', 'panel'];
  // the standard wording, as written before templates (each one Tim can change in a template or an appraisal's set-up)
  const METHODS_HEADING = WAYS_HEADING, METHODS_HEADING_OLD = 'Every way to sell, explained', METHODS_BLURB = '', METHODS_BLURB_OLD = 'Whichever way you choose, you should know how each one works. The recommended method is marked.';
  const PLANS_HEADING = 'Marketing plans', PANEL_TITLE = 'Tim is not like other agents';
  const DEFAULT_WORDS = () => ({ price: PRICE_HEADING, sell: SELL_HEADING, methods: METHODS_HEADING, methodsBlurb: METHODS_BLURB, plans: PLANS_HEADING, panelTitle: PANEL_TITLE, panel: [HEAD_AND_SHOULDERS], closing: '' });
  const WORD_LEN = { price: 120, sell: 120, methods: 120, methodsBlurb: 600, plans: 120, panelTitle: 120, panelLine: 600, closing: 1500 };
  const oneStr = (v, d) => typeof v === 'string' ? v.replace(/\s+/g, ' ').trim() : d;
  // the wording an appraisal is written with: the set-up's own, anything blank or missing as the standard wording
  function wordsOf(s) {
    const w = (s && s.words && typeof s.words === 'object' && !Array.isArray(s.words)) ? s.words : {}, d = DEFAULT_WORDS(), o = {};
    ['price', 'sell', 'methods', 'plans', 'panelTitle'].forEach(k => { o[k] = oneStr(w[k], '') || d[k]; });
    // the standard words from before look 18 read as today's: nothing is recommended any more
    if (o.sell === SELL_HEADING_OLD) o.sell = d.sell;
    if (o.price === PRICE_HEADING_OLD) o.price = d.price;   // Tim, 1 January 2027
    if (o.methods === METHODS_HEADING_OLD) o.methods = d.methods;
    // the blurb and the closing may be cleared on purpose (then none is written); the panel's lines likewise
    o.methodsBlurb = typeof w.methodsBlurb === 'string' && oneStr(w.methodsBlurb) !== METHODS_BLURB_OLD ? oneStr(w.methodsBlurb) : d.methodsBlurb;
    o.closing = typeof w.closing === 'string' ? String(w.closing).trim() : d.closing;
    o.panel = Array.isArray(w.panel) ? w.panel.map(x => oneStr(x, '')).filter(Boolean) : d.panel;
    return o;
  }
  // the order: every known block once, in the set-up's order; a block it leaves out goes back where it is written today
  function orderOf(s) {
    const want = (s && Array.isArray(s.order) ? s.order : []).map(String).filter((k, i, a) => TPL_ORDER.includes(k) && a.indexOf(k) === i);
    const out = want.slice();
    TPL_ORDER.forEach((k, i) => { if (out.includes(k)) return; const prev = TPL_ORDER.slice(0, i).reverse().find(x => out.includes(x)); out.splice(prev ? out.indexOf(prev) + 1 : 0, 0, k); });
    return out;
  }
  const offOf = s => { const o = (s && s.off && typeof s.off === 'object' && !Array.isArray(s.off)) ? s.off : {}; return TPL_OFFABLE.filter(k => o[k] === true); };
  // where Tim lives: only ever on a Pine Hill, Liberton or Dalmore appraisal, and only when its template keeps the line (dalmore not false)
  const hillLine = s => isHill(s && s.suburb) && !(s && s.dalmore === false);
  // what a template may hold: set-up only (never the suburb, who it is for, the range, the comparables, the vendor's details, their
  // photos, the lines Tim heard or a private note). The campaign length and Tim's own sentence on how he'd sell it are asked on every
  // appraisal, so a template never answers them. The database keeps the same keys (048 appraisal_template_clean).
  const TPL_KEYS = ['v', 'note', 'priceWording', 'method', 'plan', 'plansOff', 'basis', 'header', 'headerOpt', 'reviews', 'home', 'prep', 'order', 'off', 'words', 'dalmore', 'docs', 'closer', 'priorities'];
  const HEADER_KEYS = ['clip', 'focus', 'zoom', 'bright', 'speed'];
  // inside them, only these survive (the review of dd83f29): a recommendation's fields, the wording's keys, the known blocks
  const PREP_KEYS = ['what', 'why', 'cost', 'who', 'tag'], WORD_KEYS = ['price', 'sell', 'methods', 'methodsBlurb', 'plans', 'panelTitle', 'panel', 'closing'];
  const isObj = x => !!x && typeof x === 'object' && !Array.isArray(x);
  const pick = (x, keys) => { const o = {}; keys.forEach(k => { if (k in x && x[k] !== undefined) o[k] = x[k]; }); return o; };
  function templateClean(s0) {
    const s = s0 && typeof s0 === 'object' && !Array.isArray(s0) ? s0 : {}, o = { v: 1 };
    TPL_KEYS.forEach(k => { if (k !== 'v' && k in s && s[k] !== undefined) o[k] = JSON.parse(JSON.stringify(s[k])); });
    if ('prep' in o) { if (Array.isArray(o.prep)) o.prep = o.prep.filter(isObj).map(x => pick(x, PREP_KEYS)); else delete o.prep; }
    if ('words' in o) { if (isObj(o.words)) o.words = pick(o.words, WORD_KEYS); else delete o.words; }
    if ('order' in o) { if (Array.isArray(o.order)) o.order = o.order.filter(x => typeof x === 'string' && TPL_ORDER.includes(x)); else delete o.order; }
    if ('off' in o) { if (isObj(o.off)) o.off = pick(o.off, TPL_OFFABLE); else delete o.off; }
    // 049: a template holds the standard documents and links only (a PDF belongs to one property's file)
    if ('docs' in o) { if (Array.isArray(o.docs)) o.docs = docsItems(o.docs).filter(x => x.kind !== 'file'); else delete o.docs; }
    // 050: the closing panel's words (the four known keys, text only) and the Your priorities set, cleaned as the vendor will be shown it
    if ('closer' in o) { if (isObj(o.closer)) { const c = {}; Object.keys(CLOSER).forEach(k => { if (typeof o.closer[k] === 'string') c[k] = o.closer[k]; }); o.closer = c; } else delete o.closer; }
    if ('priorities' in o) { if (isObj(o.priorities) && typeof window !== 'undefined' && window.QA) o.priorities = window.QA.priSet(o.priorities); else delete o.priorities; }
    if (o.headerOpt && typeof o.headerOpt === 'object') { const h = {}; HEADER_KEYS.forEach(k => { if (k in o.headerOpt) h[k] = o.headerOpt[k]; }); o.headerOpt = h; } else delete o.headerOpt;
    if (o.header !== undefined) o.header = 'claude';   // a template can't hold an upload: its header is a library clip (or the default)
    if (o.reviews !== undefined) o.reviews = { on: !!(o.reviews && o.reviews.on) };
    if (o.home !== undefined) o.home = { on: !!(o.home && o.home.on) };
    return o;
  }
  // a template's set-up from today's built-in defaults: each keeps the Dalmore line, which only ever shows on a Pine Hill, Liberton or
  // Dalmore appraisal (so the rest of Dunedin never mentions where Tim lives, and a Dalmore home started from the fallback still does;
  // the review of dd83f29), and bespoke switches the optional extra sections on (the mockup listing and the reviews)
  function templateDefaults(kind) {
    return { v: 1, note: DEFAULT_NOTE, priceWording: PRICE_WORDING, method: 'deadline', basis: 'comparables', header: 'claude',
      reviews: { on: kind === 'bespoke' }, home: { on: kind === 'bespoke' }, prep: [], order: TPL_ORDER.filter(k => k !== 'docs'), off: {}, plansOff: [], words: DEFAULT_WORDS(), dalmore: true };
  }
  const TEMPLATE_SEEDS = [
    { name: 'Pine Hill suburbs', suburbs: ['Pine Hill', 'Liberton', 'Dalmore'], is_default: false, setup: templateDefaults('hill') },
    { name: 'Rest of Dunedin', suburbs: [], is_default: true, setup: templateDefaults('rest') },
    { name: 'Bespoke', suburbs: [], is_default: false, setup: templateDefaults('bespoke') },
  ];
  const subKey = x => String(x || '').toLowerCase().replace(/[^a-z0-9 ]/g, ' ').replace(/\s+/g, ' ').trim();
  // the template suggested for a suburb: one that lists it, else the fallback default, else the first (archived ones never)
  function suggestTemplate(list, suburb) {
    const live = (list || []).filter(t => t && !t.archived_at), k = subKey(oneSuburb(suburb));
    return (k && live.find(t => (t.suburbs || []).some(x => subKey(oneSuburb(x)) === k))) || live.find(t => t.is_default) || live[0] || null;
  }
  // an appraisal's set-up with a template applied (switching): the template's wording, sections, plans offered, header clip and switches
  // replace this appraisal's. Kept (the review of dd83f29): everything belonging to this property (who it is for, the suburb, the range,
  // the tabs, the lines heard, the mockup's photos and advertisement, an uploaded header or video, the ideal buyers), the sale method,
  // Tim's own sentence on how he'd sell it and the recommended plan (set per property), its own Before you sell items if it has any, and
  // Tim's letter if he has changed it from the one it started with (from: the template it started from, or none).
  const sameText = (a, b) => String(a == null ? '' : a).replace(/\s+/g, ' ').trim() === String(b == null ? '' : b).replace(/\s+/g, ' ').trim();
  function switchKeeps(setup, from) {
    const a = setup && typeof setup === 'object' ? setup : {}, f = templateClean(from && from.setup);
    const startNote = 'note' in f ? f.note : DEFAULT_NOTE;
    return { method: !!a.method, plan: !!a.plan, prep: prepItems(a.prep).length > 0, note: a.note != null && !sameText(a.note, DEFAULT_NOTE) && !sameText(a.note, startNote) };
  }
  function applyTemplate(setup, tpl, from) {
    const a = JSON.parse(JSON.stringify(setup && typeof setup === 'object' ? setup : {})), t = templateClean(tpl && tpl.setup), keep = switchKeeps(a, from);
    const mine = k => ['home', 'reviews', 'headerOpt', 'header'].includes(k) || keep[k];
    TPL_KEYS.forEach(k => { if (k !== 'v' && !mine(k)) delete a[k]; });
    Object.keys(t).forEach(k => { if (!mine(k)) a[k] = t[k]; });
    // the header: the template's library clip (or the library's default), unless this appraisal already uses its own upload
    if (a.header !== 'own') { a.header = 'claude'; const h = Object.assign({}, a.headerOpt || {}, t.headerOpt || {}); delete h.url; if (!(t.headerOpt || {}).clip) delete h.clip; if (Object.keys(h).length) a.headerOpt = h; else delete a.headerOpt; }
    a.home = Object.assign({}, a.home || {}, { on: !!(t.home && t.home.on) });
    a.reviews = Object.assign({}, a.reviews || {}, { on: !!(t.reviews && t.reviews.on) });
    a.v = 1; if (tpl && tpl.id) a.template = { id: String(tpl.id), name: String(tpl.name || '') };
    return isShort(a) ? putExtras(a, extrasOf(a)) : a;   // a short one keeps what he has added, and nothing the template would switch on
  }
  // what a switch replaces and what stays, in plain words, for the confirm box
  function switchSummary(setup, tpl, from) {
    const k = switchKeeps(setup, from), name = String((tpl && tpl.name) || 'this');
    const replaced = ['the headings and standard wording', 'the sections and their order', 'the plans offered', 'the header clip', 'whether the mockup listing and the reviews show']
      .concat(k.note ? [] : ['your letter'], k.prep ? [] : ['the Before you sell items'], k.method ? [] : ['the sale method'], k.plan ? [] : ['the recommended plan']);
    const kept = ['who it\'s for', 'the suburb', 'your range', 'the campaign length'].concat(k.method ? ['the sale method and your sentence on how you\'d sell it'] : ['your sentence on how you\'d sell it'],
      k.plan ? ['the recommended plan'] : [], k.prep ? ['your Before you sell items'] : [], k.note ? ['your letter, as you changed it'] : [], ['your private notes, photos, uploads and anything you have ticked']);
    const list = l => l.length > 1 ? l.slice(0, -1).join(', ') + ' and ' + l[l.length - 1] : l[0];
    return { replaced, kept, text: 'Use the ' + name + ' template?\n\nReplaced with the template\'s: ' + list(replaced) + '.\n\nKept as they are: ' + list(kept) + '.' };
  }
  // a new appraisal's set-up from its template, exactly as 048's agent_appraisal_create makes it
  const setupFromTemplate = tpl => Object.assign(templateClean(tpl && tpl.setup), tpl && tpl.id ? { template: { id: String(tpl.id), name: String(tpl.name || '') } } : {});
  // checks a template before saving (the same wording rules as an appraisal; a name; set-up only); returns a problem or ''
  function checkTemplate(name, suburbs, s) {
    const n = String(name || '').replace(/\s+/g, ' ').trim();
    if (!n) return 'Give the template a name.';
    if (n.length > 80) return 'Keep the name under 80 characters.';
    if ((suburbs || []).length > 40) return 'A template can suit up to 40 suburbs.';
    const wp = wordsProblem(wordsOf(s)); if (wp) return wp;
    const dp = docsProblem(s.docs); if (dp) return dp;
    if ((Array.isArray(s.prep) ? s.prep : []).filter(x => x && oneLine(x.what)).length > PREP_MAX) return 'Before you sell holds up to ' + PREP_MAX + ' recommendations.';
    const cp = closerProblem(s); if (cp) return cp;
    for (const t of [n].concat(suburbs || [])) { const p = wordingProblem(t); if (p) return p; }
    { const p = wordingOf(s || {}); if (p) return p; }
    return '';
  }

  // writes the standard sections, in the agreed order, from the set-up. ctx: { address, preparedOn, cat: { PACKAGES, ITEMS, CATALOGUE }, book: planBook(the record) }
  // Returns { title, sections, fields }. Nothing is priced here: every figure is one Tim typed.
  // 048: the order, the blocks switched off and the wording come from the set-up (a copy of its template's); with none of them set,
  // exactly the sections written before templates.
  function writeStandard(s, ranges, ctx) {
    const all = s, short = extrasOf(all), h = k => !isBasic(all) || short.includes(k); if (short.length) s = shortSetup(all);
    const c = ctx || {}, book = c.book || planPick(s).book, pick = planFor(s, book), m = wayOf(s.method) || { key: '', name: '' }, who = String(s.preparedFor || '').trim(), W = wordsOf(s), off = offOf(s);
    const fields = { ranges: (ranges || []).map((r, i) => ({ key: r.key || String.fromCharCode(65 + i), option: String(r.option || '').trim(), involves: '', low: Math.round(+r.low), high: Math.round(+r.high) })),
      method: { name: m.name, key: m.key, text: String(s.methodText || '').trim() } };
    const priceWording = String(s.priceWording == null ? PRICE_WORDING : s.priceWording).trim().slice(0, 1500);
    const note = String(s.note == null ? DEFAULT_NOTE : s.note).split(/\n\s*\n/).map(x => x.replace(/\s+/g, ' ').trim()).filter(Boolean);
    const panel = W.panel.slice();
    if (hillLine(s)) panel.push(DALMORE_LINE);
    else if (!isHill(s.suburb) && String(s.suburbLink || '').trim()) panel.push(String(s.suburbLink).trim());
    const inc = incLine(c.cat, book);
    // LW3 phase B (036): only what Tim has ticked or uploaded is written; with none of it, the sections are exactly as phase A wrote them
    const b = phaseB(s), pi = prepItems(s.prep), closing = paras(W.closing);
    const seen = INSPECTED[s.inspected] ? [{ type: 'para', text: INSPECTED[s.inspected] }] : [], none = noSalesOf(s), noneSaid = none ? [{ type: 'heading', text: NO_SALES_HEADING }, { type: 'para', text: none }] : [];
    if (isBasic(s) && !short.length) {
      const nt = paras(BASIC_NOTE); if (isShort(s)) b.header = null;
      fields.method = { name: '', key: '', text: '' };
      return { title: (c.address ? c.address + ': ' : '') + 'Market Appraisal', fields, sections: (b.header ? [b.header] : []).concat(
        { type: 'byline', text: (who ? 'Prepared for ' + who + ' by Tim McGuire' : 'Prepared by Tim McGuire') + ', McGuire Real Estate, ' + longDate(c.preparedOn) },
        { type: 'heading', text: NOTE_HEADING }, nt.map((t, i) => i ? { type: 'para', text: t } : { type: 'para', cls: 'lede', text: t }),
        noneSaid, { type: 'heading', text: W.price }, seen,
        Object.assign({ type: 'opinion' }, priceWording ? { wording: priceWording } : {}), { type: 'docs', items: docsOf(s) }) };
    }
    const blocks = {
      letter: note.length ? [{ type: 'heading', text: NOTE_HEADING }].concat(note.map((t, i) => i === 0 ? { type: 'para', cls: 'lede', text: t } : { type: 'para', text: t })) : [],
      intro: b.before.filter(x => x.type === 'intro'), heard: b.before.filter(x => x.type === 'heard'), home: b.before.filter(x => x.type === 'home'), buyers: b.before.filter(x => x.type === 'buyers'),
      // 047: "Before you sell", directly above the price, only when Tim has written at least one recommendation
      prep: pi.length ? [{ type: 'prep', items: pi }] : [],
      price: [{ type: 'heading', text: W.price }, Object.assign({ type: 'opinion' }, priceWording ? { wording: priceWording } : {})],
      sell: [{ type: 'heading', text: W.sell }, { type: 'method' }, waveFor(s.campaign, ''), stepsFor(s.campaign, '')],
      methods: [{ type: 'heading', text: W.methods }].concat(W.methodsBlurb ? [{ type: 'para', text: W.methodsBlurb }] : [], [{ type: 'methodcards', rec: m.key, items: wayItems(s) }]),
      plans: [{ type: 'heading', text: W.plans }, Object.assign({ type: 'plans', items: plansFor(pick.plan, c.cat, s.plansOff, book, typeof APL !== 'undefined' ? APL.bandOf(ranges) : 'tm_mid'), included: inc }, book ? { book } : {}, pick.sel ? { start: pick.sel } : {})],
      panel: [{ type: 'panel', title: W.panelTitle, items: panel }],
      reviews: b.reviews ? [b.reviews] : [],
      closing: closing.map(t => ({ type: 'para', text: t })),
      // 049: Key documents, always there (the REA guides can't be removed)
      docs: [{ type: 'docs', items: docsOf(s) }],
    };
    // a short one that has grown: only what he has added, and of that only what is ready. The price says how he inspected the home, and any reason there are no sales comes before it
    if (isBasic(all)) {
      if (!h('how') || extraNeeds(s, 'how')) { blocks.sell = []; blocks.methods = []; fields.method = { name: '', key: '', text: '' }; } if (!h('mkt') || extraNeeds(s, 'mkt')) blocks.plans = [];
      const two = ['home', 'buyers', 'sell', 'methods', 'plans', 'reviews'].some(k => blocks[k].length && !(k === 'methods' && off.includes(k))); if (!two) blocks.panel = blocks.closing = [];
      blocks.price.splice(1, 0, ...seen); const at = orderOf(s).find(k => k === 'price' || (k === 'prep' && blocks.prep.length)); blocks[at] = noneSaid.concat(blocks[at]);
    }
    const hides = isBasic(all) ? off.filter(k => k === 'methods' || k === 'panel') : off;   // he has added it here, whatever his template leaves out
    const sections = [{ type: 'byline', text: (who ? 'Prepared for ' + who + ' by Tim McGuire' : 'Prepared by Tim McGuire') + ', McGuire Real Estate, ' + longDate(c.preparedOn) }]
      .concat(b.pvideo ? [b.pvideo] : [], ...orderOf(s).filter(k => !hides.includes(k)).map(k => blocks[k]));
    // 050: the closing panel, always last (its words; the start date Tim proposed, if any)
    if (h('up')) { const w = closerOf(s); sections.push(Object.assign({ type: 'closer' }, w, ISO_DAY.test(String(s.startDate || '')) ? { start: s.startDate } : {})); }
    if (b.header) sections.unshift(b.header);
    return { title: (c.address ? c.address + ': ' : '') + 'Market Appraisal', sections, fields };
  }

  /* ───────── LW3 phase B (036): the header, a video introduction, What I heard from you, their home as a mockup listing, the
     ideal buyers and Google reviews. Each section carries the stage of the presentation it belongs to (LW4), draws its own heading,
     and draws nothing at all when it has nothing to show (Tim, 28 November 2026). ───────── */
  const STAGES = { header: 1, intro: 1, heard: 1, home: 2, buyers: 2, reviews: 3 };
  const MOCKUP_LABEL = 'A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.';
  const LIBRARY_CREDIT = 'DunedinNZ';
  const VIDEO_URL = /\.(mp4|webm|mov)(?:[?#]|$)/i;
  const CLIP_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
  // the header library's default (041, Tim 30 November 2026: "default to the signal hill aerial one"): an appraisal written from its
  // set-up with no header of its own, and not "Use my own", draws the default clip at the usual framing and speed. Exactly the section
  // migration 041's appraisal_snapshot_build puts first in a sealed copy, so the live page and the copy draw alike. Nothing is saved.
  const defaultHeader = id => ({ type: 'header', stage: 1, src: 'clip', clip: String(id), kind: 'video', credit: 'DunedinNZ', focus: { x: 50, y: 50 }, zoom: 1, bright: 1, speed: 0.6 });
  function withDefaultHeader(rec, defaultId) {
    const secs = ((rec && rec.sections) || []).filter(x => x && typeof x === 'object');
    if (!CLIP_ID.test(String(defaultId || '')) || !(rec && rec.setup && rec.setup.v) || rec.setup.header === 'own' || secs.some(x => x.type === 'header')) return rec;
    return Object.assign({}, rec, { sections: [defaultHeader(defaultId)].concat(rec.sections || []) });
  }
  const httpsUrl = u => /^https:\/\/[^\s"'<>]+$/.test(String(u || '').trim()) && String(u).length <= 1000;
  const num0 = (v, lo, hi, d) => { const n = +v; return isFinite(n) && v !== '' && v != null ? Math.max(lo, Math.min(hi, n)) : d; };
  // the header clip (Tim, 28 November 2026, 9:22am): a segment of 4 to 12 seconds (8 unless Tim sets it), played slowly (0.5 to 1.0,
  // 0.6 unless Tim sets it). A file the browser can't shorten is accepted only up to 12 seconds and 50 MB.
  const CLIP = { min: 4, max: 12, len: 8, speedMin: 0.5, speedMax: 1, speed: 0.6, maxBytes: 50 * 1024 * 1024, width: 1280, bulky: 12 * 1024 * 1024, trim: 8 };
  // How a header clip plays (Tim, 30 November 2026: "the slowmo video is too jerky. the clips i have supplied are already slowed, so
  // lets only slowmo and clip videos that are too bulky storage/loading wise"): at its normal speed (1x), whole, as supplied, and
  // looped. Only a bulky file (over CLIP.bulky, 12 MB) is trimmed: the browser plays its first CLIP.trim (8) seconds and loops them
  // (a media fragment, #t=0,8, so the rest need not load), still at 1x. The file itself is never re-encoded or changed (the library's
  // licence): trimming and looping are playback only. A copy sealed before 044 (look under 3) plays as it was sealed: its segment's own
  // slow speed, whole. Returns { speed, trim } (trim 0: the whole clip).
  function clipPlay(sec, asset) {
    if (OLD_LOOK < 3) return { speed: clipSpeed(sec && sec.speed), trim: 0 };
    const b = +((asset || {}).bytes); return { speed: 1, trim: isFinite(b) && b > CLIP.bulky ? CLIP.trim : 0 };
  }
  const clipSpeed = v => Math.round(num0(v, CLIP.speedMin, CLIP.speedMax, CLIP.speed) * 100) / 100;
  // a segment length Tim typed: the number, or '' when it is outside 4 to 12 seconds
  const clipLen = v => { const n = +v; return v !== '' && v != null && isFinite(n) && n >= CLIP.min && n <= CLIP.max ? n : ''; };
  const paras = t => String(t || '').split(/\n\s*\n/).map(x => x.replace(/\s+/g, ' ').trim()).filter(Boolean);
  // the same, but a single line break inside a paragraph stays one (so a line holding {{reach}} can go without its neighbours)
  const parasNl = t => String(t || '').split(/\n\s*\n/).map(x => x.split('\n').map(l => l.replace(/\s+/g, ' ').trim()).filter(Boolean).join('\n')).filter(Boolean);
  // the facts a mockup listing may show, in the order a listing shows them. Never the owners (Relab), rates, valuations, the title or
  // legal description, and never the bedroom count on its own: the room wording comes only from Tim's call on each room (FVC.wording).
  const HOME_FACTS = [['pType', 'Type'], ['living_dining', 'Living and dining'], ['pBath', 'Bathrooms'], ['ensuites', 'Ensuites'], ['toilets', 'Toilets'],
    ['pFloor', 'Floor area'], ['pLand', 'Land area'], ['levels', 'Levels'], ['pYear', 'Year built'], ['pBuild', 'Construction'],
    ['hHeat', 'Heating'], ['hCeil', 'Ceiling insulation'], ['hUnder', 'Underfloor insulation'], ['hWalls', 'Wall insulation'], ['hWin', 'Windows'], ['pHeat', 'Heating'],
    ['garaging', 'Garaging'], ['parking_spaces', 'Parking spaces'], ['pPark', 'Parking'], ['extra_spaces', 'Extra spaces'], ['outdoor', 'Outdoors'], ['outlook', 'Outlook'], ['title_type', 'Title']];
  const HOME_FACT_KEYS = HOME_FACTS.map(x => x[0]);
  // the facts on offer for the mockup, from the property profile (028): only the keys above, only a chosen value, never one from Relab.
  // wording: FVC.wording(rooms), Tim's call on each room, shown first as "Rooms". Returns [{ key, label, value }].
  function homeFacts(facts, wording) {
    const out = [];
    if (String(wording || '').trim()) out.push({ key: 'rooms', label: 'Rooms', value: String(wording).trim() });
    HOME_FACTS.forEach(([k, label]) => { const x = (facts || []).find(y => y && y.key === k && y.value_id && y.source !== 'relab');
      if (!x) return; let v = x.display || (Array.isArray(x.value) ? x.value.join(', ') : x.value);
      if (typeof window !== 'undefined' && window.WARM && window.WARM.KEYS.includes(k)) v = window.WARM.fact(k, x.value);   // 133: in a few words, without the owner's own
      v = String(v == null ? '' : v).replace(/\s+/g, ' ').trim(); if (!v || /^(unknown|n\/?a|none|-)$/i.test(v)) return;
      if ((k === 'pFloor' || k === 'pLand') && /^\d+(\.\d+)?$/.test(v)) v = Number(v).toLocaleString('en-NZ') + ' m²';
      out.push({ key: k, label, value: v }); });
    // 133: once Heating has an answer of its own, pHeat is the owner's "Anything else?" note, not a fact about the home
    if ((facts || []).some(x => x && x.key === 'hHeat' && x.value_id && x.source !== 'relab')) { const i = out.findIndex(x => x.key === 'pHeat'); if (i >= 0) out.splice(i, 1); }
    // parking once: the count when there is one, otherwise the description
    return out.some(x => x.key === 'parking_spaces') ? out.filter(x => x.key !== 'pPark') : out;
  }
  const tickedLines = h => ((h && h.lines) || []).filter(l => l && l.ticked && String(l.text || '').trim()).map(l => String(l.text).replace(/\s+/g, ' ').trim());
  // the phase B sections from the set-up: { header, before: [the sections that go before the opinion of price], reviews }
  function phaseB(s) {
    const o = { header: null, before: [], reviews: null, pvideo: null }, ho = s.headerOpt || {};
    const frame = { focus: { x: num0((ho.focus || {}).x, 0, 100, 50), y: num0((ho.focus || {}).y, 0, 100, 50) }, zoom: num0(ho.zoom, 1, 3, 1), bright: num0(ho.bright, 0.5, 1.5, 1) };
    // 041 (Tim, 30 November 2026): "Leave it to Claude" with a clip picked from his header library (ho.clip); a link typed before the
    // library (ho.url) still draws; neither: no header is written, and the library's default is drawn (withDefaultHeader)
    const clip = s.header !== 'own' && CLIP_ID.test(String(ho.clip || '')) ? String(ho.clip) : '';
    if (s.header === 'own' ? !!ho.asset : clip || httpsUrl(ho.url)) {
      o.header = s.header === 'own'
        ? Object.assign({ type: 'header', stage: STAGES.header, src: 'asset', asset: String(ho.asset), kind: ho.kind === 'video' ? 'video' : 'image', credit: String(ho.credit || '').replace(/\s+/g, ' ').trim().slice(0, 120) }, frame)
        : clip ? Object.assign({ type: 'header', stage: STAGES.header, src: 'clip', clip, kind: 'video', credit: LIBRARY_CREDIT }, frame)
        : Object.assign({ type: 'header', stage: STAGES.header, src: 'library', url: String(ho.url).trim(), kind: VIDEO_URL.test(ho.url) ? 'video' : 'image', credit: LIBRARY_CREDIT }, frame);
      // a video header is a short slow loop (Tim, 28 November 2026, 9:22am): its playback speed, 0.5 to 1.0, 0.6 unless Tim sets it
      if (o.header.kind === 'video') o.header.speed = clipSpeed(ho.speed);
    }
    // a personal address on YouTube or Vimeo (Tim, 28 November 2026) goes above the letter; when there is one, it wins over an uploaded
    // introduction, which is then left out
    const pv = pvOf(s.pvideo);
    if (pv) o.pvideo = { type: 'pvideo', stage: STAGES.intro, provider: pv.provider, id: pv.id, hash: pv.hash || '' };
    else if (s.intro && s.intro.asset) o.before.push({ type: 'intro', stage: STAGES.intro, asset: String(s.intro.asset) });
    const lines = tickedLines(s.heard);
    if (lines.length) o.before.push({ type: 'heard', stage: STAGES.heard, items: lines });
    const hm = s.home || {}, ad = hm.ad && hm.ad.ticked && (String(hm.ad.title || '').trim() || String(hm.ad.body || '').trim()) ? { title: String(hm.ad.title || '').replace(/\s+/g, ' ').trim(), paras: parasNl(hm.ad.body) } : null;
    const photos = (hm.photos || []).filter(Boolean).map(String);
    if (hm.on && (photos.length || ad)) o.before.push({ type: 'home', stage: STAGES.home, label: MOCKUP_LABEL, photos,
      details: (hm.details || []).filter(d => Array.isArray(d) && String(d[0] || '').trim() && String(d[1] || '').trim()).map(d => [String(d[0]), String(d[1])]), ad });
    const by = s.buyers || {};
    // Buyer development: the copy of the plan kept in the set-up (setup.buyers.copy, brought up to date by the portal until it is sent)
    if (by.plan) { const c = by.copy; if (by.ticked && c) o.before.push({ type: 'buyers', stage: STAGES.buyers, people: (c.people || []).map(p => ({ name: String(p.name || ''), who: String(p.who || ''), uses: (p.uses || []).map(u => ({ space: String(u.space || ''), use: String(u.use || '') })) })), summary: String(c.summary || ''), vision: String(c.vision || '') }); }
    else if (by.ticked && (String(by.text || '').trim() || (by.tags || []).length)) o.before.push({ type: 'buyers', stage: STAGES.buyers, text: String(by.text || '').trim(), tags: (by.tags || []).map(t => String(t).trim()).filter(Boolean) });
    if (s.reviews && s.reviews.on) o.reviews = { type: 'reviews', stage: STAGES.reviews, max: 6 };
    return o;
  }
  // checks the sections screen before saving; returns a problem in plain words, or ''. Every line is checked, ticked or not: the
  // database's wording guard reads the whole set-up, so a line saying "as is" or naming a fee can't even be kept as a draft.
  const REACH_HEADING = 'Your contact line ({{reach}}) can go in your note and other paragraphs, but not in a heading or name.';
  // Call, Text and Email all off (the profile loaded) while Tim's wording holds {{reach}}: the contact line would come out as nothing, so
  // saving or sending is refused until he turns a way on or takes the token out. The drawing still drops the sentence, as a backstop.
  const REACH_OFF = 'Your contact line ({{reach}}) is in your wording, but Call, Text and Email are all switched off. Turn one on in your settings, or take {{reach}} out.';
  function reachOffProblem(s, extra) {
    if (!Array.isArray(site().channels) || reachText()) return '';
    return /\{\{reach\}\}/.test(JSON.stringify([s || {}, extra || []])) ? REACH_OFF : '';
  }
  // the plan's lines a seller would read, each checked like the rest
  const planLines = by => { const c = by.plan && by.copy; return !c ? [] : [['Buyer development, the summary', c.summary], ['Buyer development, the shared vision', c.vision]]
    .concat(...(c.people || []).map(p => [['Buyer development, ' + (p.name || 'a buyer'), p.name], ['Buyer development, ' + (p.name || 'a buyer'), p.who]].concat((p.uses || []).map(u => ['Buyer development, ' + (p.name || 'a buyer'), u.space + ': ' + u.use])))); };
  function checkSections(s) {
    const ho = s.headerOpt || {};
    if (s.header !== 'own' && String(ho.url || '').trim() && !httpsUrl(ho.url)) return 'The header link must start with https:// and be the link to the photo or video itself.';
    const hm = s.home || {}, by = s.buyers || {}, ad = hm.ad || {};
    const named = [].concat(((s.heard && s.heard.lines) || []).map((l, i) => ['Line ' + (i + 1) + ' of What I heard', l && l.text]),
      [['The advertisement', ad.title], ['The advertisement', ad.body], ['The ideal buyers', by.plan ? '' : by.text]], (by.plan ? [] : by.tags || []).map(t => ['The ideal buyers', t]), planLines(by),
      [['The credit line', ho.credit]], (hm.details || []).map(d => ['A key detail', (d || []).join(' ')]));
    if (adReachProblem(ad)) return adReachProblem(ad);
    if ([ad.title, ho.credit].concat((hm.details || []).map(d => (d || []).join(' '))).some(t => /\{\{reach\}\}/.test(String(t || '')))) return REACH_HEADING;
    const off = reachOffProblem(s); if (off) return off;
    for (const [where, t] of named) { const w = wordingProblem(t) || contactProblem(t); if (w) return where + ': ' + w.charAt(0).toLowerCase() + w.slice(1) + ' Change it or take it out, then save.'; }
    return '';
  }
  // a link, phone number or email in a line a vendor reads: never allowed (the same test as the drafting function's, fn/prefill_shared.ts)
  const CONTACT_RE = [/\b(?:https?:\/\/|www\.)\S+/i, /\]\([^)]*\)/, /(?:\+\s?64|\b0)[\s().-]*\d(?:[\s().-]*\d){5,10}\b/, /[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]/];
  const contactProblem = t => CONTACT_RE.some(re => re.test(String(t || ''))) ? 'Take out the link, phone number or email: they don\'t belong in this wording.' : '';
  // Small build 1, part (c) (Tim, 12 and 15 December 2026): what the wording guard refuses in the mockup advertisement (title and wording), in
  // plain words, for the note at the box. It runs the very same tests as checkSections (wordingProblem, CONTACT_RE, and {{reach}} in the title or wording,
  // which the advertisement never takes: 16 December 2026) and so refuses nothing more and nothing less; it only says which and why. [] when nothing.
  // `where` is 'title' or 'wording'. The note never cuts anything: the box keeps what Tim typed.
  function adRefusals(title, body) {
    const out = [], WHY = AD_CTA_WHY();
    [['title', title], ['wording', body]].forEach(([where, t]) => {
      const s = String(t || ''), at = where === 'title' ? 'In the title: ' : '';
      if (CONTACT_RE[2].test(s)) out.push({ kind: 'phone', where, text: at + 'A phone number can\'t go in the mockup advertisement.' });
      if (CONTACT_RE[3].test(s)) out.push({ kind: 'email', where, text: at + 'An email address can\'t go in the mockup advertisement.' });
      if (CONTACT_RE[0].test(s) || CONTACT_RE[1].test(s)) out.push({ kind: 'link', where, text: at + 'A web link can\'t go in the mockup advertisement.' });
      if (BANNED[0].test(s)) out.push({ kind: 'asis', where, text: at + 'The words "as is" can\'t go in the mockup advertisement. Write "current condition" instead.' });
      else if (feeWords(s)) out.push({ kind: 'fee', where, text: at + 'Fee or commission wording can\'t go in the mockup advertisement.' });
      if (/\{\{reach\}\}/.test(s)) out.push({ kind: 'reach-' + (where === 'title' ? 'title' : 'wording'), where, text: at + 'Your contact line ({{reach}}) can\'t go in the mockup advertisement. ' + WHY });
    });
    return out;
  }
  // The advertisement never says how to reach Tim (Tim, 16 December 2026): it ends with a call to action, "Contact Tim, today." or
  // "Contact Tim, now." The first name comes from About and contact; with no name there it reads "Contact me, today."
  function adCta(word) { return 'Contact ' + (String(site().name || '').trim().split(/\s+/)[0] || 'me') + ', ' + (word || 'today') + '.'; }
  // the one rule for {{reach}} in the mockup advertisement: Sections save, and the Send page when the advertisement would be sent
  function adReachProblem(ad, forSend) {
    if (!/\{\{reach\}\}/.test(String((ad || {}).title || '') + '\n' + String((ad || {}).body || ''))) return '';
    return 'The mockup advertisement holds your contact line ({{reach}}). The advertisement doesn\'t say how to reach you. ' + (forSend ? 'Open Sections, end it with a call to action such as "' + adCta() + '", save, then send.' : AD_CTA_WHY() + ' Change it or take it out, then save.');
  }
  // does the advertisement go in what is sent? the same test as phaseB: the mockup on, the advertisement ticked and not blank
  function adIsSent(s) { const hm = (s && s.home) || {}, ad = hm.ad || {}; return !!(hm.on && ad.ticked && (String(ad.title || '').trim() || String(ad.body || '').trim())); }
  function sendAdProblem(s) { return adIsSent(s) ? adReachProblem(s.home.ad, true) : ''; }
  function AD_CTA_WHY() { return 'End with a call to action instead, such as "' + adCta() + '"'; }
  const styleOf = sec => 'object-position:' + num0((sec.focus || {}).x, 0, 100, 50) + '% ' + num0((sec.focus || {}).y, 0, 100, 50) + '%;transform-origin:' + num0((sec.focus || {}).x, 0, 100, 50) + '% ' + num0((sec.focus || {}).y, 0, 100, 50) + '%;transform:scale(' + num0(sec.zoom, 1, 3, 1) + ');filter:brightness(' + num0(sec.bright, 0.5, 1.5, 1) + ')';
  // the header: a photo, or a video that plays muted and looped, with its still frame for paper and for reduced motion. A library
  // photo is credited "DunedinNZ"; Tim's own carries his credit line if he wrote one. Nothing to show: no header at all.
  // head: the kicker and the title, laid over the foot of the header as in the sample (none in the Sections screen's preview)
  // preview: the Sections screen's small preview, with no title and no Pause button (it has nothing to pause there)
  function hero(sec, ev, head, preview) {
    let url = '', still = '', mime = '';
    if (sec.src === 'library') { if (!httpsUrl(sec.url)) return ''; url = sec.url; }
    let a = null;
    if (sec.src !== 'library') { a = ((ev && ev.assets) || {})[sec.src === 'clip' ? sec.clip : sec.asset]; if (!a || !a.url) return ''; url = a.url; still = a.still || ''; mime = a.mime || ''; }
    const st = styleOf(sec), credit = String(sec.credit || '').trim(), play = clipPlay(sec, a);
    const media = sec.kind === 'video'
      ? '<video class="apv-hero-m" autoplay muted loop playsinline preload="metadata" data-speed="' + esc(play.speed) + '"' + (play.trim ? ' data-trim="' + esc(play.trim) + '"' : '') + (still ? ' poster="' + esc(still) + '"' : '') + ' style="' + st + '" aria-hidden="true"><source src="' + esc(url + (play.trim ? '#t=0,' + play.trim : '')) + '"' + (mime ? ' type="' + esc(mime) + '"' : '') + '></video>'
        + (still ? '<img class="apv-hero-still" src="' + esc(still) + '" alt="" style="' + st + '">' : '')
      : '<img class="apv-hero-m" src="' + esc(url) + '" alt="" style="' + st + '">';
    // a video header has the sample's Pause and Play button (screen only; it stays still for reduced motion)
    return '<figure class="apv-hero' + (sec.kind === 'video' ? ' vid' : '') + (sec.kind === 'video' && !still ? ' nostill' : '') + (head ? ' has-head' : '') + '" data-stage="' + esc(sec.stage) + '">' + media
      + (credit ? '<figcaption class="apv-credit">' + esc((sec.src === 'library' || sec.src === 'clip' ? (sec.kind === 'video' ? 'Video: ' : 'Photo: ') : '') + credit) + '</figcaption>' : '')
      + (sec.kind === 'video' && !preview ? '<button type="button" class="apv-vbtn no-print" data-apv-nav data-apv-vid>Pause</button>' : '')
      + (head ? '<div class="apv-hero-in">' + head + '</div>' : '') + '</figure>';
  }
  // A YouTube or Vimeo link, read for its id only: the page builds the player's address itself (youtube-nocookie.com/embed/ID,
  // player.vimeo.com/video/ID) and never uses the link as pasted. Returns { provider, id, hash } or null.
  function videoEmbed(u) {
    let x; try { x = new URL(String(u || '').trim()); } catch (_) { return null; }
    if (x.protocol !== 'https:' || x.username || x.password || x.port) return null;
    const h = x.hostname.toLowerCase(), seg = x.pathname.split('/').filter(Boolean), YT = /^[A-Za-z0-9_-]{11}$/;
    if (['youtube.com', 'www.youtube.com', 'm.youtube.com'].includes(h)) {
      const id = seg[0] === 'watch' ? x.searchParams.get('v') : ['embed', 'shorts', 'live'].includes(seg[0]) ? seg[1] : null;
      return id && YT.test(id) ? { provider: 'youtube', id } : null;
    }
    if (h === 'youtu.be') return seg[0] && YT.test(seg[0]) ? { provider: 'youtube', id: seg[0] } : null;
    if (h === 'vimeo.com' || h === 'www.vimeo.com' || h === 'player.vimeo.com') {
      const i = seg.findIndex(p => /^[0-9]{6,12}$/.test(p)); if (i < 0) return null;
      if (h === 'player.vimeo.com' && seg[0] !== 'video') return null;
      const hash = seg[i + 1] && /^[0-9a-f]{6,20}$/.test(seg[i + 1]) ? seg[i + 1] : (x.searchParams.get('h') && /^[0-9a-f]{6,20}$/.test(x.searchParams.get('h')) ? x.searchParams.get('h') : '');
      return { provider: 'vimeo', id: seg[i], hash };
    }
    return null;
  }
  // what the set-up keeps for the personal video: the provider, the id and Vimeo's privacy hash, never the link as typed.
  // pvOf reads it back (or an older set-up that kept the link, read through videoEmbed); videoUrl rebuilds a plain link for the field.
  function pvOf(pv) {
    if (!pv || typeof pv !== 'object') return null;
    if (pv.provider === 'youtube' && /^[A-Za-z0-9_-]{11}$/.test(String(pv.id || ''))) return { provider: 'youtube', id: String(pv.id) };
    if (pv.provider === 'vimeo' && /^[0-9]{6,12}$/.test(String(pv.id || ''))) return { provider: 'vimeo', id: String(pv.id), hash: /^[0-9a-f]{6,20}$/.test(String(pv.hash || '')) ? String(pv.hash) : '' };
    return pv.url ? videoEmbed(pv.url) : null;
  }
  const videoUrl = v => !v ? '' : v.provider === 'youtube' ? 'https://youtu.be/' + v.id : 'https://vimeo.com/' + v.id + (v.hash ? '/' + v.hash : '');
  const embedSrc = v => v.provider === 'youtube' ? 'https://www.youtube-nocookie.com/embed/' + encodeURIComponent(v.id) + '?rel=0&autoplay=1'
    : 'https://player.vimeo.com/video/' + encodeURIComponent(v.id) + '?autoplay=1&dnt=1' + (v.hash ? '&h=' + encodeURIComponent(v.hash) : '');
  // the personal address: a poster with a play button; the player loads only when the vendor presses it, so nothing calls YouTube or
  // Vimeo until then. Screen only: print shows nothing for it.
  function pvideo(sec) {
    if (!sec || !['youtube', 'vimeo'].includes(sec.provider) || !(sec.provider === 'youtube' ? /^[A-Za-z0-9_-]{11}$/ : /^[0-9]{6,12}$/).test(String(sec.id || ''))) return '';
    const v = { provider: sec.provider, id: String(sec.id), hash: /^[0-9a-f]{6,20}$/.test(String(sec.hash || '')) ? String(sec.hash) : '' };
    return '<section class="apv-pvideo no-print" data-stage="' + esc(sec.stage) + '"><div class="apv-pv-box"><button type="button" class="apv-pv-play" data-apv-nav data-apv-embed="' + esc(embedSrc(v)) + '" data-apv-embed-title="A personal message from Tim">'
      + '<span class="apv-pv-icon" aria-hidden="true"></span><span class="apv-pv-t">A personal message from Tim</span><span class="apv-pv-s">' + esc('Press play to watch. It opens from ' + (v.provider === 'youtube' ? 'YouTube' : 'Vimeo') + '.') + '</span></button></div></section>';
  }
  // Tim's video introduction: played by the vendor (not on its own), with its still frame in print
  function intro(sec, ev) {
    const a = ((ev && ev.assets) || {})[sec.asset]; if (!a || !a.url) return '';
    return '<section class="apv-intro' + (a.still ? '' : ' nostill') + '" data-stage="' + esc(sec.stage) + '"><h2>' + (OLD_LOOK < 5 ? 'A short video from me' : 'A short video from Tim') + '</h2><div class="apv-intro-box"><video controls playsinline preload="metadata"' + (a.still ? ' poster="' + esc(a.still) + '"' : '') + '><source src="' + esc(a.url) + '"' + (a.mime ? ' type="' + esc(a.mime) + '"' : '') + '></video>'
      + (a.still ? '<img class="apv-intro-still" src="' + esc(a.still) + '" alt="' + (OLD_LOOK < 5 ? 'A still from my video introduction' : 'A still from Tim\'s video introduction') + '">' : '') + '</div></section>';
  }
  // "Before you sell" (047): nothing to recommend, nothing drawn (no heading, no chip). Drawn only from look 6: a copy sealed before
  // never had one. The tie to the price shows only with two ranges (the "as it is" estimate and the one with the work done).
  function prep(sec, f) {
    if (OLD_LOOK < 6) return '';
    const items = prepItems(sec.items).map(x => Object.assign({}, x, { what: reachPlain(x.what).trim(), why: reachPlain(x.why).trim(), cost: reachPlain(x.cost).trim(), who: reachPlain(x.who).trim() })).filter(x => x.what);
    if (!items.length) return '';
    const two = ((f && f.ranges) || []).filter(r => r && r.low > 0 && r.high > 0).length === 2;
    return '<section class="apv-prep"><h2>' + esc(PREP_HEADING) + '</h2><p class="apv-lede">' + esc(PREP_LEDE) + '</p><ol class="apv-prep-list">'
      + items.map(x => '<li class="apv-prep-i" data-tag="' + x.tag + '"><p class="apv-prep-tag"><span class="apv-tag prep-' + x.tag + '">' + esc(PREP_TAGS[x.tag]) + '</span></p><h3>' + esc(x.what) + '</h3>'
        + (x.why ? '<p>' + esc(x.why) + '</p>' : '')
        + (x.cost || x.who ? '<dl class="apv-prep-dl">' + (x.cost ? '<div><dt>Rough cost</dt><dd>' + esc(x.cost) + '</dd></div>' : '') + (x.who ? '<div><dt>Who can do it</dt><dd>' + esc(x.who) + '</dd></div>' : '') + '</dl>' : '')
        + '</li>').join('') + '</ol>'
      + (two ? '<p class="apv-prep-tie">' + esc(PREP_TIE) + '</p>' : '') + '</section>';
  }
  // Key documents (049): drawn from look 7. Live, a standard document is the file the page serves today (ev.stdDocs, from guides.json,
  // or the files above) and a PDF on the property file shows only while it can be shared (ev.docFiles); a sealed copy draws what was
  // frozen. ev.docOpens (Tim's own views only): when each was last opened by a vendor.
  let DRAW_LIVE = true, DRAW_SECS = [];
  const assetBase = () => brand.assets || 'https://packages.dunnerstunner.co.nz/onboarding/assets/';
  function docsSection(sec, ev) {
    if (OLD_LOOK < 7) return '';
    const e = ev || {}, std = e.stdDocs || {}, opens = e.docOpens || null;
    const rows = (Array.isArray(sec.items) ? sec.items : []).filter(it => it && typeof it === 'object' && typeof it.id === 'string' && String(it.title || '').trim()).map(it => {
      let href = '', kind = '', file = false;
      if (it.kind === 'std' && it.std === 'packages') { href = DRAW_LIVE ? DOC_STD.packages.url : String(it.url || ''); kind = 'Website'; }
      else if (it.kind === 'std' && DOC_STD[it.std]) {
        const f = DRAW_LIVE ? ((std[it.std] && std[it.std].file) || DOC_STD[it.std].file) : it.file, v = DRAW_LIVE ? ((std[it.std] && std[it.std].file) ? std[it.std].version : DOC_STD[it.std].version) : it.version;
        if (!/^(guides\/)?[A-Za-z0-9_-][A-Za-z0-9._-]*\.pdf$/.test(String(f || ''))) return '';
        href = assetBase() + f; kind = 'PDF' + (DOC_STD[it.std].locked ? ', from the Real Estate Authority' : '') + (v ? ', ' + v : '');
      } else if (it.kind === 'link') { href = String(it.url || ''); kind = 'Website'; try { kind = 'Website: ' + new URL(href).hostname.replace(/^www\./, ''); } catch (_) { } }
      else if (it.kind === 'file') { if (DRAW_LIVE ? !(e.docFiles && e.docFiles[it.doc]) : !it.path) return ''; file = true; kind = 'PDF'; }
      // 051 (look 9): a library document, live while it is in the library (ev.libFiles), sealed as the copy of one version
      else if (it.kind === 'lib') { if (OLD_LOOK < 9 || (DRAW_LIVE ? !(e.libFiles && e.libFiles[it.lib]) : !it.path)) return ''; file = true; kind = 'PDF'; }
      else return '';
      if (!file && !httpsUrl(href)) return '';
      const op = opens && opens[it.id] ? '<p class="apv-doc-opened no-print">' + esc(opens[it.id]) + '</p>' : '';
      const btn = file ? '<button type="button" class="apv-doc-btn no-print" data-apv-doc="' + esc(it.id) + '" data-apv-file>Download</button>'
        : '<a class="apv-doc-btn no-print" href="' + esc(href) + '" target="_blank" rel="noopener" data-apv-doc="' + esc(it.id) + '">' + (kind === 'Website' || /^Website/.test(kind) ? 'Open' : 'Download') + '</a>';
      return '<li class="apv-doc-i" data-doc-id="' + esc(it.id) + '"><div class="apv-doc-t"><h3>' + esc(String(it.title).trim()) + '</h3><p class="apv-doc-k">' + esc(kind) + '</p>' + op
        + (file ? '<p class="apv-print-only apv-doc-where">On your appraisal page</p>' : '<p class="apv-print-only apv-doc-where" translate="no">' + esc(href) + '</p>') + '</div>' + btn + '</li>';
    }).filter(Boolean);
    if (!rows.length) return '';
    return '<section class="apv-docs"' + (OLD_LOOK >= 19 ? ' data-quiet' : '') + '><h2>' + esc(DOCS_HEADING) + '</h2><p class="apv-lede">' + esc(DOCS_LEDE) + '</p><ul class="apv-doc-list">' + rows.join('') + '</ul></section>';
  }
  function heard(sec, f) {
    const items = (sec.items || []).map(x => reachPlain(x)).filter(x => String(x || '').trim()); if (!items.length) return '';
    // plain text only: escaped, never a link or markup (the review of 5b248b9)
    // the sample's cards, two to a row on a wide screen; each line is Tim's own, ticked (the sample's card titles have no field yet)
    return '<section class="apv-heard" data-stage="' + esc(sec.stage) + '"><h2>What I heard from you</h2><p class="apv-lede">Before any numbers, here is what you told me matters. Everything on this page is built around it.</p><ul class="apv-heard-list">' + items.map(x => '<li>' + quote(x) + '</li>').join('') + '</ul></section>';
  }
  // their home as a listing could show it, clearly a mockup: Tim's photos in his order, the key details he ticked, his advertisement.
  // With no photo to show and no advertisement ticked, nothing is drawn.
  function home(sec, ev) {
    const ph = (sec.photos || []).map(id => ((ev && ev.homePhotos) || {})[id]).filter(p => p && p.url), ad = sec.ad && (sec.ad.title || (sec.ad.paras || []).length) ? sec.ad : null;
    if (!ph.length && !ad) return '';
    const figs = (sec.details || []).filter(d => d && String(d[0] || '').trim() && String(d[1] || '').trim());
    const car = carousel(ph.map((p, k) => ({ url: p.url, alt: 'Photo ' + (k + 1) + ' of ' + ph.length + (p.room ? ', ' + p.room : '') })), 'Photos of your home');
    // the sample's layout: the photos beside the draft advertisement, then the key details as a grid of facts
    const adH = ad ? '<div class="apv-adraft"><p class="apv-kick">Draft advertisement</p>' + (ad.title ? '<h3>' + esc(ad.title) + '</h3>' : '') + (ad.paras || []).map(p => reachPlain(p)).filter(p => String(p).trim()).map(p => '<p>' + quote(p) + '</p>').join('') + '</div>' : '';
    return '<section class="apv-home" data-stage="' + esc(sec.stage) + '"><h2>Your home, as buyers would see it</h2><p class="apv-mock"><span class="apv-tag mock">Mockup</span> ' + esc(MOCK_LINE) + '</p>'
      + '<div class="apv-home-card">' + (car && adH ? '<div class="apv-two">' + car + adH + '</div>' : car + adH) + (figs.length ? '<dl class="apv-figs apv-facts">' + figs.map(([k, v]) => '<div><dt>' + esc(k) + '</dt><dd>' + esc(v) + '</dd></div>').join('') + '</dl>' : '')
      + '</div></section>';
  }
  // a swipeable photo strip (the sample's carousel): the arrows and the count sit over the photo; in print only the first photo shows
  function carousel(ph, label) {
    const list = (ph || []).filter(p => p && p.url); if (!list.length) return '';
    return '<div class="apv-car" data-n="' + list.length + '"><div class="apv-car-strip" tabindex="0" aria-label="' + esc(label) + '">' + list.map((p, k) => '<img src="' + esc(p.url) + '" alt="' + esc(p.alt || '') + '"' + (k ? ' loading="lazy"' : '') + ' decoding="async">').join('') + '</div>'
      + (list.length > 1 ? '<div class="apv-car-ctl no-print"><button type="button" class="apv-car-btn prev" data-car="-1" aria-label="Previous photo">‹</button><span class="apv-car-at" aria-live="polite">1 of ' + list.length + '</span><button type="button" class="apv-car-btn next" data-car="1" aria-label="Next photo">›</button></div>' : '') + '</div>';
  }
  // Buyer development (085): the section written from the plan: the summary, each chosen buyer with how they'd use the home, and the line
  // you agreed. Only a section with its own list of people is drawn this way; every other one is drawn below exactly as it always was
  function planBuyers(sec) {
    const line = t => quote(reachPlain(t)), para = t => parasNl(t).map(p => reachPlain(p)).filter(p => p.trim()).map(p => '<p>' + quote(p) + '</p>').join('');
    const ps = sec.people.filter(p => p && String(p.name || '').trim());
    if (!ps.length && !String(sec.summary || '').trim() && !String(sec.vision || '').trim()) return '';
    return '<section class="apv-buyers apv-bdev" data-stage="' + esc(sec.stage) + '"><h2>' + esc(BUYERS_HEADING) + '</h2>' + para(sec.summary)
      + ps.map(p => '<div class="apv-buyer"><h3>' + esc(p.name) + '</h3>' + para(p.who) + ((p.uses || []).length ? '<dl class="apv-uses">' + p.uses.map(u => '<div><dt>' + esc(u.space) + '</dt><dd>' + line(u.use) + '</dd></div>').join('') + '</dl>' : '') + '</div>').join('')
      + (String(sec.vision || '').trim() ? '<p class="apv-vision"><span>Our shared vision</span> ' + line(sec.vision) + '</p>' : '') + '</section>';
  }
  function buyers(sec, f) {
    if (Array.isArray(sec.people)) return planBuyers(sec);
    const tags = (sec.tags || []).map(t => reachPlain(t)).filter(t => String(t || '').trim()), text = parasNl(sec.text).map(p => reachPlain(p)).filter(p => p.trim());
    if (!text.length && !tags.length) return '';
    return '<section class="apv-buyers" data-stage="' + esc(sec.stage) + '"><h2>' + esc(OLD_LOOK < 2 ? OLD_HEADINGS.buyers : BUYERS_HEADING) + '</h2>' + text.map(p => '<p>' + quote(p) + '</p>').join('')
      + (tags.length ? '<p class="apv-tags">' + tags.map(t => '<span class="apv-tag">' + esc(t) + '</span>').join(' ') + '</p>' : '') + '</section>';
  }
  // which of Tim's reviews a vendor reads: ticked, still on Google, and words a vendor may read; newest first
  const reviewsShown = (list, max) => (list || []).filter(r => r && r.ticked && !r.removed_at && !wordingProblem(r.body) && r.rating >= 1 && r.rating <= 5)
    .sort((a, b) => (a.reviewed_on < b.reviewed_on ? 1 : a.reviewed_on > b.reviewed_on ? -1 : 0)).slice(0, max || 6);
  function reviews(sec, ev) {
    const rs = reviewsShown(ev && ev.reviews, sec.max); if (!rs.length) return '';
    return '<section class="apv-reviews" data-stage="' + esc(sec.stage) + '"><h2>' + (OLD_LOOK < 5 ? 'What my clients say' : 'What clients say') + '</h2><div class="apv-revs">' + rs.map(r => '<figure class="apv-rev"><p class="apv-stars" aria-label="' + esc(r.rating + ' out of 5 stars') + '">' + '★'.repeat(r.rating) + '<span class="off">' + '★'.repeat(5 - r.rating) + '</span></p>'
      + (String(r.body || '').trim() ? '<blockquote><p>' + quote(r.body) + '</p></blockquote>' : '') + '<figcaption>' + esc(r.reviewer) + (monthYear(r.reviewed_on) ? ', ' + esc(monthYear(r.reviewed_on)) : '')
      + (httpsUrl(r.url) ? ' <a class="no-print" href="' + esc(r.url) + '" target="_blank" rel="noopener">Read it on Google</a>' : '') + '</figcaption></figure>').join('') + '</div>'
      + '<p class="apv-note">' + (OLD_LOOK < 5 ? 'From my Google reviews.' : 'From Tim\'s Google reviews.') + ' Reviewers are named by first name or initial only.</p></section>';
  }
  // anything in what was written that a vendor would read and must never see
  function sectionsProblem(sections) { return wordingOf(sections); }
  // ev (LW3 phase C, 034): the evidence drawn live from the database, for an appraisal written from its set-up:
  // { comps: the shown comparables in order (vendor fields only), photos: { compId: [{ url, alt }] }, months: market_months rows,
  //   market: show the Dunedin market report }. It goes in before the opinion of price. With no ev, or nothing in it, the page is
  //   exactly as phase A (and 032) drew it.
  // The look (Tim, 28 November 2026: "not looking like the original example"): the approved sample of 24 November 2026. A top bar
  // with the logo and a row of chips that jump to each section; the kicker and the title (over the header photo or video when there
  // is one); the sections in their order, each heading with an anchor; the sale methods and the plans inside the campaign, as in the
  // sample; and the closing line. Every style is scoped under .apv-doc, so the rest of the portal is unchanged.
  // APPR.brand: the logo files, set once by the page (none in the node tests, so no logo is drawn there).
  // site: Tim's About and contact from the site-wide settings (038, site_profile_public, with image links made by the page):
  // { name, licence, phone, email, photo_url, about: { tim: { heading, body, image_url }, agency: {...} }, channels: [{ key, value }] }.
  // Nothing in it is written here: no name, phone or email is ever typed into the appraisal's drawing.
  const brand = { light: '', dark: '', site: null };
  const site = () => brand.site || {};
  const aboutTabs = () => [['tim', 'Tim'], ['agency', 'McGuire Real Estate']].map(([k, label]) => { const a = (site().about || {})[k] || {}; return { key: k, label, heading: cleanV(a.heading, 120), body: String(a.body || '').trim(), image: httpsUrl(a.image_url) || /^blob:|^data:image\//.test(String(a.image_url || '')) ? String(a.image_url) : '' }; })
    .filter(t => t.heading || t.body || t.image);
  // The phone and email the appraisal shows (the signature line, the closing line, the print contact line) all come from here. Off
  // means off (Tim, 28 November 2026): the phone only while Call or Text is on, the email only while Email is on. site_profile_public()
  // already leaves them out when their switches are off; this checks again, so nothing a vendor sees can show them.
  function contactFor(S) {
    S = S || {}; const on = k => ((S.channels || []).some(c => c && c.key === k && c.on !== false));
    const phone = String(S.phone || '').trim(), email = String(S.email || '').trim(), call = !!phone && on('call'), text = !!phone && on('text');
    return { phone: call || text ? phone : '', email: email && on('email') ? email : '', call, text };
  }
  // how to reach Tim, in the letter's words, as the switches allow: "call or text me on ...", "call me on ...", "text me on ...", else
  // "email me at ..." when only Email is on, else nothing (and the sentence holding it is left out)
  function reachText() {
    const cf = contactFor(site());
    if (cf.phone) return (cf.call && cf.text ? 'call or text me on ' : cf.call ? 'call me on ' : 'text me on ') + cf.phone;
    return cf.email ? 'email me at ' + cf.email : '';
  }
  // Tim's own words with {{reach}} in them, as plain text (escaped by whoever draws it): the token becomes reachText(); with every way
  // to reach him off, only the sentence holding it goes ("Thank you. Any questions, {{reach}}." keeps "Thank you.")
  function reachPlain(t) {
    t = String(t == null ? '' : t); if (!/\{\{reach\}\}/.test(t)) return t;
    const r = reachText(); if (r) return t.replace(/\{\{reach\}\}/g, () => r);
    // every way off: a line break is always a boundary; within a line a . ! or ? ends a sentence only when whitespace or the end follows
    // (closing ** or _ marks and quotes may come between), and never after e.g. i.e. etc. St. Mt. No. approx. vs., nor inside a link.
    // Only the sentences holding the token go; a line left empty goes with them.
    // "etc." ends a sentence when a capital follows ("etc. Any"); "No." is a non-end only before a digit ("No. 5"); the rest never end one
    const ABBR = ['e.g', 'i.e', 'mr', 'mrs', 'ms', 'dr', 'st', 'mt', 'approx', 'vs'];
    const cut = line => {
      if (!/\{\{reach\}\}/.test(line)) return line;
      const links = []; line.replace(/\[[^\]]*\]\([^)]*\)/g, (m, i) => { links.push([i, i + m.length]); return m; });
      const parts = []; let from = 0, m; const re = /[.!?]+/g;
      while ((m = re.exec(line))) {
        const i = m.index, e = i + m[0].length; if (links.some(l => i >= l[0] && i < l[1])) continue;
        const tail = /^(?:\*\*|__|\*|_|["')\]])*/.exec(line.slice(e))[0], after = line.slice(e + tail.length);
        if (after && !/^\s/.test(after)) continue;
        if (m[0] === '.') {
          const wd = (/([A-Za-z.]+)$/.exec(line.slice(0, i)) || [, ''])[1].toLowerCase();
          if (ABBR.includes(wd) || (wd === 'etc' && !/^\s+[A-Z]/.test(after)) || (wd === 'no' && /^\s+\d/.test(after))) continue;
        }
        const w = /^\s*/.exec(after)[0]; parts.push(line.slice(from, e + tail.length + w.length)); from = e + tail.length + w.length; re.lastIndex = from;
      }
      parts.push(line.slice(from));
      return parts.filter(x => !/\{\{reach\}\}/.test(x)).join('').replace(/[ \t]+$/, '');
    };
    return t.split('\n').map(l => ({ l, had: /\{\{reach\}\}/.test(l) })).map(o => ({ l: cut(o.l), had: o.had })).filter(o => !(o.had && !o.l.trim())).map(o => o.l).join('\n').trim();
  }
  // the closing line's verb: "Call or text", "Call" or "Text", as the switches allow
  const reachVerb = cf => cf.call && cf.text ? 'Call or text' : cf.call ? 'Call' : cf.text ? 'Text' : '';
  // the About button on the point of difference panel (it opens the overlay the page owns), and, on paper, the contact line and both
  // About sections in full. Nothing there: no button, nothing printed.
  function aboutBits() {
    const S = site(), tabs = aboutTabs(), cf = contactFor(S), contact = [cf.phone, cf.email].filter(Boolean);
    if (!tabs.length && !contact.length && !S.photo_url) return '';
    return '<p class="apv-about-row no-print"><button type="button" class="apv-about-btn" data-apv-nav data-about-open>About Tim and McGuire Real Estate</button></p>'
      + '<div class="apv-print-only apv-about-print">' + (contact.length ? '<p class="apv-about-contact">' + esc([S.name].concat(contact).filter(Boolean).join(' · ')) + '</p>' : '')
      + tabs.map(t => '<div class="apv-about-p"><h4>' + esc(t.heading || ('About ' + t.label)) + '</h4>' + (t.image ? '<img src="' + esc(t.image) + '" alt="' + esc(t.label) + '">' : '') + paras(t.body).map(x => '<p>' + esc(x) + '</p>').join('') + '</div>').join('') + '</div>';
  }
  // the mockup's label, as in the sample (the section still stores its longer label, MOCKUP_LABEL, for the record)
  const MOCK_LINE = 'A draft only. Nothing here is advertised or live.';
  // the chips' short names for the headings the appraisal writes; any other heading keeps its own words
  const NAV = [[/^what i heard/i, 'What I heard'], [/^a short video from (me|tim)$/i, 'Video'], [/^your home, as buyers would see it$/i, 'Your home'], [/^(the buyers i have in mind|which buyers would be attracted to your property)$/i, 'Your buyers'],
    [/^the price evidence at a glance$/i, 'Price evidence'], [/^sales and current listings$/i, 'Sales and listings'], [/^the (.+) market$/i, m => m[1] + ' market'],
    [/^(my opinion of price|the price opinion)$/i, () => OLD_LOOK < 5 ? 'My opinion' : 'Price opinion'], [/^the price estimate$/i, m => OLD_LOOK < 20 ? m[0] : 'Price estimate'], [/^(how i would sell it|recommended marketing method)$/i, 'Campaign'], [/^your campaign$/i, m => OLD_LOOK < 18 ? m[0] : 'Campaign'], [/^what (my )?clients say$/i, 'Reviews'], [/^everything that sold in (.+) last month$/i, m => m[1] + ' last month'],
    [/^every home sold in .+ in the past year$/i, 'The past year\'s sales'], [/^before you sell$/i, 'Before you sell'], [/^key documents$/i, 'Documents'], [/^when you're ready, so is tim$/i, 'Next step']];
  const navLabel = t => { for (const [re, l] of NAV) { const m = re.exec(t); if (m) return typeof l === 'function' ? l(m) : l; } return t; };
  const NOTE_HEADING = 'A note from Tim';
  /* ───────── look 16 (Tim, 28 December 2026): the sellers' pages. "each next page should logically be attractive to them" ───────── */
  const PAGE_NAMES = ['Where it sits in the market', 'What it takes to get it seen', 'The finer details'], PRICE_PAGE = PRICE_HEADING;
  // page three (look 17, 119): the sign-up page. Locked here, always: signup-ui.js fills it when Tim presents, or has opened it for the seller reading it
  const LOCKED_PAGE = '<div class="apv-page no-print" data-page="3"><h2 class="apv-page-h">' + PAGE_NAMES[2] + '</h2><div data-signup-box><div class="apv-card"><h3 class="apv-h3">Tim will open this with you</h3><p>This page is for when you\'re talking it through together, in person or on a call.</p></div></div></div>';
  const PAGE_OF = { byline: 1, intro: 1, pvideo: 1, heard: 1, prep: 1, opinion: 1, ranges: 1, home: 2, buyers: 2, method: 2, wave: 2, campaign: 2, methods: 2, methodcards: 2, plans: 2, panel: 2, reviews: 2, closer: 2, docs: 0 }, PRICED = ['prep', 'opinion', 'ranges'], placeOf = t => OLD_LOOK >= 20 && PRICED.includes(t) ? 'price' : PAGE_OF[t];
  // the page a section goes on: its own; a heading's (and any line under it) is that of the part it introduces; the note is page one, and words
  // with nothing after them follow what came before, or close page two
  function pageOf(secs, i, before) {
    const t = secs[i].type; if (PAGE_OF[t] != null) return placeOf(t);
    if (t === 'heading' || (t === 'para' && i && secs[i - 1].type === 'heading')) {
      if (String((t === 'heading' ? secs[i] : secs[i - 1]).text || '').trim() === NOTE_HEADING) return 1;
      for (let j = i + 1; j < secs.length && secs[j].type !== 'heading'; j++) if (PAGE_OF[secs[j].type] != null) return placeOf(secs[j].type);
    }
    if (t === 'para' && before === 1 && !secs.slice(0, i).some(x => PAGE_OF[x.type] === 2 || x.type === 'opinion')) return 1;
    return t === 'para' ? 2 : before || 2;
  }
  // to look 18 the button was "Let's plan your campaign"; Tim's words from look 19 (31 December 2026)
  const nextPage = () => '<section class="apv-next no-print"' + (OLD_LOOK >= 19 ? ' data-last' : '') + '><h3>See your home the way buyers would</h3><p>Your listing, who\'s likely to buy, and the weeks ahead.</p><button type="button" class="apv-cp-btn" data-apv-nav data-apv-page="2">' + (OLD_LOOK >= 19 ? 'Customising Your Campaign' : 'Let\'s plan your campaign') + '</button></section>';
  // look 20: the way from the comparables to the price. On an appraisal with no other pages it shows only once there is a question to ask there (styles.html)
  const nextPrice = () => '<section class="apv-next no-print" data-last data-to-price><h3>What buyers are likely to pay</h3><button type="button" class="apv-cp-btn" data-apv-nav data-apv-page="price">See price estimate</button></section>';
  // paying for the marketing: what List Now's own site says (listnow.co.nz, read 28 December 2026), and never how Tim's agreement is worded
  const LIST_NOW_URL = 'https://www.listnow.co.nz/faq';
  const WAYS_TO_PAY = '<section class="apv-pay"><h3 class="apv-h3">Ways to pay</h3><p>Marketing, and any work to get your home ready, can go on one invoice through List Now. You don\'t need to decide how to pay now. You choose when the invoice arrives.</p>'
    + '<div class="apv-pay-two"><div class="apv-card"><h4>Pay the invoice</h4><p>At no extra cost, on standard invoice terms.</p><p class="apv-note">Paying by card can add a card fee.</p></div>'
    + '<div class="apv-card"><h4>Or take a loan</h4><p>Usually repaid from your sale.</p><p class="apv-note">This is a loan from List Now, not from Tim. You pay interest and fees, it\'s secured against your home, and it can fall due before you sell. List Now decides if you qualify.</p></div></div>'
    + '<p class="no-print"><a href="' + LIST_NOW_URL + '" target="_blank" rel="noopener">Read List Now\'s rates and terms</a></p><p>Property Credit, another lender, is available too. It has its own rates and terms. Ask Tim if you\'d like to know more.</p>'
    + '<p class="apv-pay-none">Tim takes no commission or payment from List Now, Property Credit or anyone else he recommends to you. He recommends them on merit.</p></section>';
  // the weeks: "When: what", the when in bold; a line written before look 16 has no when
  const weeks = s => '<section class="apv-weeks"><h3 class="apv-h3">' + esc(WEEKS_HEADING) + '</h3><ol>' + (s.items || []).map(x => { const m = /^((?:Before|Week|Month|After|In|Any)[^:]{0,40}): ([\s\S]+)$/.exec(String(x)); return '<li>' + (m ? '<strong>' + esc(m[1]) + '</strong><span>' + esc(capital(m[2])) + '</span>' : '<span>' + esc(x) + '</span>') + '</li>'; }).join('') + '</ol><p class="apv-note">' + esc(WEEKS_NOTE) + '</p></section>';
  // which page is open, on whatever drew it (the sellers' link, presenting, his own look). Opens at its top
  function openPage(doc, n, go) {
    if (!doc || !doc.dataset.on) return; doc.dataset.on = String(n);
    doc.querySelectorAll('.apv-pagetab').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.apvPage === String(n))));
    if (!go) return; const t = doc.querySelector('.apv-pages'); if (t) { t.scrollIntoView({ block: 'start' }); const b = t.querySelector('[data-apv-page="' + n + '"]'); if (b) b.focus({ preventScroll: true }); }
  }
  if (typeof document !== 'undefined' && document.addEventListener) document.addEventListener('click', e => {
    const b = e.target && e.target.closest ? e.target.closest('[data-apv-page]') : null; if (b) return openPage(b.closest('.apv-doc'), b.dataset.apvPage, true);
  });
  const METHODS_NOTE = 'A general summary. The Real Estate Authority\'s guides at settled.govt.nz explain each method in full.';
  function render(rec, ev) {
    const was = OLD_LOOK; OLD_LOOK = rec && rec.look >= 1 && rec.look < LOOK ? Math.floor(rec.look) : LOOK;
    try { return draw(rec, ev); } finally { OLD_LOOK = was; }
  }
  function draw(rec, ev) {
    // only a live, unsent appraisal (no look) has its stored words mapped; a sealed copy draws exactly the words it was sealed with (the
    // review of 3cd8cb3: a copy's set-up always reads as written, so a hand-loaded appraisal's copy would otherwise lose Tim's own words;
    // a set-up copy sealed at look 2 or later already holds the new words, written at Send by 043 and 046)
    const written = !!(rec && rec.setup && rec.setup.v), live = !(rec && rec.look), now = written && live && OLD_LOOK >= 5;
    const f0 = (rec && rec.fields) || {};
    const f = now && f0.method && typeof f0.method === 'object' && remethod(f0.method.text) !== f0.method.text ? Object.assign({}, f0, { method: Object.assign({}, f0.method, { text: remethod(f0.method.text) }) }) : f0;
    const secs = ((rec && rec.sections) || []).filter(s => s && typeof s === 'object').map(s => now ? reword(s)
      // look 20: Send still seals the heading as his draft stored it, and it is drawn in today's words, as "Recommended marketing method" is from look 18
      : written && OLD_LOOK >= 20 && s.type === 'heading' && reKey(s.text) === reKey(PRICE_HEADING_OLD) ? Object.assign({}, s, { text: PRICE_HEADING }) : s);
    // 049: a live appraisal written from its set-up with no list of its own draws the standard list at the end, as Send seals it
    if (written && live && OLD_LOOK >= 7 && !secs.some(s => s.type === 'docs')) secs.push({ type: 'docs', items: docsDefault() });
    // 050: likewise the closing panel with the standard words, as Send seals it
    if (written && live && OLD_LOOK >= 8 && !isBasic(rec.setup) && !secs.some(s => s.type === 'closer')) secs.push({ type: 'closer' });
    // look 21: a draft is drawn at the price list it will be sent with, whenever it was written, so its paper and its list agree
    if (written && live && OLD_LOOK >= 21 && rec.status !== 'sent') { secs.forEach((s, i) => { if (s.type === 'plans') secs[i] = plansAt(rec, s); }); }
    // look 18: the ways to sell sit between the chart and the weeks ahead, wherever their block was
    const ways = OLD_LOOK >= 18 && written;
    if (ways) {
      const m = secs.findIndex(s => s.type === 'methodcards'), ty = j => (secs[j] || {}).type, a = ty(m - 1) === 'heading' ? m - 1 : ty(m - 1) === 'para' && ty(m - 2) === 'heading' ? m - 2 : m;
      if (m >= 0 && secs.some(s => s.type === 'campaign')) { const cut = secs.splice(a, m - a + 1); secs.splice(secs.findIndex(s => s.type === 'campaign') + 1, 0, ...cut); }
    }
    DRAW_LIVE = live; DRAW_SECS = secs;
    // the kicker and the title: an appraisal written from its set-up is headed by its address, as in the sample
    const title = written && String(rec.address || '').trim() ? rec.address : (rec && rec.title) || 'Market appraisal';
    const date = rec && rec.prepared_on ? longDate(rec.prepared_on) : '';
    const head = (written || date ? '<p class="apv-kick apv-kick-top">Appraisal' + (date ? ' · ' + esc(date) : '') + '</p>' : '') + '<h1>' + esc(title) + '</h1>';
    // phase B: the header (a photo or video across the top) carries the title over its foot; with no header, the title on its own
    const heroSec = secs.find(s => s.type === 'header'), heroHtml = heroSec ? hero(heroSec, ev, head) : '';
    const parts = []; let letter = false;
    // the letter's signature, as in the sample: name, phone and email (the email when the page has given it)
    const S = site(), CF = contactFor(S), sigLine = [S.name, CF.phone, CF.email].filter(x => String(x || '').trim());
    const sig = sigLine.length ? '<p class="apv-sig">' + esc(sigLine.join(' · ')) + '</p>' : '';
    const paged = written && OLD_LOOK >= 16, on2 = []; let pg = 1;   // look 16: which page each part belongs to
    for (let i = 0; i < secs.length; i++) {
      while (on2.length < parts.length) on2.push(pg);
      if (paged) pg = pageOf(secs, i, pg);
      const s0 = secs[i], nx = secs[i + 1] || {}, nx2 = secs[i + 2] || {};
      const s = written && (live || (ways && String(s0.text || '').trim() === SELL_HEADING_OLD)) && OLD_LOOK >= 2 && s0.type === 'heading' && RENAMED[String(s0.text || '').trim().toLowerCase()] ? Object.assign({}, s0, { text: RENAMED[String(s0.text).trim().toLowerCase()] }) : s0;
      if (s.type === 'header') continue;
      // the note reads as the sample's letter: no heading over it, and the signature line after its last paragraph
      if (s.type === 'heading' && String(s.text || '').trim() === NOTE_HEADING) { letter = written; continue; }
      if (letter && s.type === 'para') { parts.push(section(s, f, ev)); if (nx.type !== 'para') { parts.push(sig); letter = false; } continue; }
      letter = false;
      // the "Prepared for" line has no place on the sample's screen: it is kept for print only
      if (s.type === 'byline') { parts.push('<p class="apv-by apv-print-only">' + inline(s.text, f) + '</p>'); continue; }
      // every way to sell: one card with its heading, its line, each method, and the general note (the sample's "ways a home can be sold")
      const mAt = nx.type === 'methodcards' ? 1 : nx.type === 'para' && nx2.type === 'methodcards' ? 2 : 0;
      // no method to explain or no plan to show: no heading, no line, no strip (Tim, 28 November 2026: nothing there, nothing shown)
      if (s.type === 'heading' && mAt && !((mAt === 2 ? nx2 : nx).items || []).length) { i += mAt; continue; }
      if (s.type === 'heading' && nx.type === 'plans' && !(nx.items || []).length) { i++; continue; }
      if (ways && (s.type === 'methodcards' || (s.type === 'heading' && mAt))) {
        const h = mAt ? String(s.text || '').trim() : '', b = mAt === 2 ? String(nx.text || '').trim() : '';
        parts.push(waysCard(mAt === 2 ? nx2 : mAt ? nx : s, h === METHODS_HEADING_OLD ? '' : h, b === METHODS_BLURB_OLD ? '' : b)); i += mAt; continue;
      }
      if (ways && s.type === 'method') { const t = String((f.method || {}).text || '').trim(); if (!t || AUTO_METHOD.test(t)) continue; }
      if (ways && s.type === 'campaign') { parts.push(section(plainWave(s), f, ev)); continue; }
      if (s.type === 'heading' && mAt) { parts.push('<div class="apv-card apv-mcard"><h3 class="apv-h3">' + inline(s.text, f) + '</h3>' + (mAt === 2 ? '<p class="apv-note">' + inline(nx.text, f) + '</p>' : '') + section(mAt === 2 ? nx2 : nx, f, ev) + '<p class="apv-note">' + esc(METHODS_NOTE) + '</p></div>'); i += mAt; continue; }
      // the marketing plans sit inside the campaign under a smaller heading, as in the sample's "Choose your marketing"
      if (s.type === 'heading' && nx.type === 'plans') { parts.push('<h3 class="apv-h3 apv-plans-h">' + inline(s.text, f) + '</h3>' + (OLD_LOOK >= 21 ? '' : '<p class="apv-note no-print"><span class="apv-narrow">Swipe to compare the plans.</span><span class="apv-wide">Use the arrows to compare the plans.</span> ' + (OLD_LOOK < 5 ? 'The one I recommend for your home is shown first.' : 'The recommended plan is shown first.') + '</p>') + section(nx, f, ev) + (paged ? WAYS_TO_PAY : '')); i++; continue; }
      // look 16: the steps of the campaign are "The weeks ahead", with no dates
      if (paged && s.type === 'list' && ((secs[i - 1] || {}).type === 'campaign' || (ways && (secs[i - 1] || {}).type === 'methodcards'))) { parts.push(weeks(ways ? Object.assign({}, s, { items: (s.items || []).filter(x => !METHOD_STEP.test(String(x))) }) : s)); continue; }
      parts.push(section(s, f, ev));
      if (paged && s.type === 'plans') parts.push(WAYS_TO_PAY);
    }
    while (on2.length < parts.length) on2.push(pg);
    const extra = written && ev ? evidence(ev, f, rec) : '';
    if (extra) {
      // the evidence goes in before the opinion of price: find where that heading landed among the parts
      let at = parts.findIndex(p => /^<h2>(my opinion of price|the price opinion|the price estimate)<\/h2>$/i.test(p));
      // 047: "Before you sell" stays directly above the price, so the evidence goes in above it
      if (at > 0 && /^<section class="apv-prep">/.test(parts[at - 1])) at--;
      // 048: a price heading a template renamed: the heading just above the opinion (the evidence goes above it, as above the standard one)
      if (at < 0) { const o = parts.findIndex(p => p.indexOf('class="apv-opinion"') >= 0); at = o > 0 && /^<h2>[\s\S]*<\/h2>$/.test(parts[o - 1]) ? o - 1 : o; if (at > 0 && /^<section class="apv-prep">/.test(parts[at - 1])) at--; }
      if (at < 0) at = parts.findIndex(p => p.indexOf('class="apv-opinion"') >= 0); if (at < 0) at = paged ? on2.filter(p => p === 1).length : parts.length; parts.splice(at, 0, extra); on2.splice(at, 0, 1);
    }
    // the closing line, on an appraisal written from its set-up (the sample's "When you're ready, I'm ready"; from look 5, "so is Tim")
    if (written && CF.phone && OLD_LOOK < 8) parts.push('<section class="apv-close"><h2 class="apv-close-h">' + (OLD_LOOK < 5 ? 'When you\'re ready, I\'m ready' : 'When you\'re ready, so is Tim') + '</h2><p>Questions at any stage? ' + esc(reachVerb(CF)) + ' ' + esc(String(S.name || '').split(' ')[0] || 'me') + ' on <strong>' + esc(CF.phone) + '</strong>.</p></section>');
    // a heading with nothing under it is not drawn, so it gets no chip either (Tim, 28 November 2026: no empty headings)
    // (a section that draws its own heading, such as Key documents, leaves the heading before it with nothing under it too)
    const bare = p => /^<h2>[\s\S]*<\/h2>$/.test(p) || /^<section class="apv-(close|docs|cp)"[ >]/.test(p);
    const keep = list => list.filter(p => p).filter((p, j, a) => !(/^<h2>[\s\S]*<\/h2>$/.test(p) && (j === a.length - 1 || bare(a[j + 1]))));
    // each section heading gets an anchor, and a chip in the jump bar
    const nav = []; let k = 0;
    // look 16: page one is where the home sits in the market and ends at the price; page two is what it takes to get it seen. Both are in the
    // one document (print has both), and the key documents show whichever is open. Look 19: they come above the last step of
    // page one (the way to page two) and of page two (the closing panel). Page three is the fee and the agreement, so it opens on them, with no documents over it (styles.html)
    const pick = (n, but) => keep(parts.filter((p, j) => on2[j] === n && !(but && but(p)))).join(''), two = paged ? pick(2) : '', last = p => OLD_LOOK >= 19 && /^<section class="apv-cp"/.test(p), closing = parts.filter((p, j) => on2[j] === 2 && last(p)).join('');
    const pg1 = h => '<div class="apv-page" data-page="1">' + h + '</div>', pg2 = h => '<div class="apv-page" data-page="2">' + h + '</div>', h2 = '<h2 class="apv-page-h">' + esc(PAGE_NAMES[1]) + '</h2>', docs = two ? pick(0) : '';
    // page three comes with the closing panel: every appraisal has one, but for a short one nobody has added it to. With that panel and nothing else beside it there is no page two: the panel ends the price
    const three = secs.some(s => s.type === 'closer'), bare2 = two && OLD_LOOK >= 20 && three && !pick(2, last), LAST = three ? LOCKED_PAGE : '';
    // look 20: the price is its own page between them, with the documents and the way to page two under it. With no page two (a basic appraisal) the two parts
    // are there, all on one page unless a question goes before the price
    const price = OLD_LOOK >= 20 && paged ? pick('price') : '', pgP = h => '<div class="apv-page" data-page="price">' + h + '</div>', one = two ? '' : price && pick(1) ? pg1(pick(1) + nextPrice()) + pgP(price + pick(0)) : '';
    const above = !two ? '' : (heroHtml ? '' : '<div class="apv-head">' + head + '</div>') + (bare2 ? pg1(pick(1) + nextPrice()) + pgP(price) : price ? pg1(pick(1) + nextPrice()) + pgP(price) + pg2(h2 + pick(2, last)) : OLD_LOOK >= 19 ? pg1(pick(1)) + pg2(h2 + pick(2, last)) : pg1(pick(1) + nextPage()) + pg2(h2 + two) + (OLD_LOOK >= 17 ? LOCKED_PAGE : ''));
    const end = bare2 ? pgP(closing) + LOCKED_PAGE : two && OLD_LOOK >= 19 ? (price ? pgP(nextPage()) : pg1(nextPage())) + (closing ? pg2(closing) : '') + LAST : '';
    const body = two ? above + docs + end : (heroHtml ? '' : '<div class="apv-head">' + head + '</div>') + (one || keep(parts).join('')), cut2 = body.indexOf('data-page="2"'), cut0 = above.length, cutEnd = cut0 + docs.length;
    const inDocs = off => two ? off >= cut0 && off < cutEnd : /<section class="apv-docs"[^>]*>$/.test(body.slice(0, off)), pageAt = off => { const m = body.slice(0, off).match(/<div class="apv-page[^>]* data-page="[^"]+"/g); return m ? /data-page="([^"]+)"$/.exec(m[m.length - 1])[1] : 0; };
    const anchored = body.replace(/<h2>([\s\S]*?)<\/h2>/g, (m, inner, off) => { const id = 'apv-s' + (++k), label = navLabel(inner.replace(/<[^>]+>/g, '').trim()); nav.push([id, label, price ? inDocs(off) ? 'docs' : pageAt(off) : !two || (off >= cut0 && off < cutEnd) ? 0 : off > cut2 ? 2 : 1]); return '<h2 id="' + id + '">' + inner + '</h2>'; });
    const logo = brand.light ? '<span class="apv-logo"><img class="logo-light" src="' + esc(brand.light) + '" alt="McGuire Real Estate">' + (brand.dark ? '<img class="logo-dark" src="' + esc(brand.dark) + '" alt="McGuire Real Estate">' : '') + '</span>' : '';
    const jump = nav.length > 1 ? '<nav class="apv-jump no-print" aria-label="Sections">' + nav.map(([id, l, n]) => '<a class="apv-chip" href="#' + id + '" data-apv-go="' + id + '"' + (n ? ' data-page="' + n + '"' : '') + '>' + l + '</a>').join('') + '</nav>' : '';
    // the profile picture in a circle, opposite the logo (it opens the About overlay); no picture, no circle
    const av = /^(https:\/\/|blob:|data:image\/)/.test(String(S.photo_url || '')) ? '<button type="button" class="apv-avatar" data-apv-nav data-about-open aria-label="' + esc('About and contact' + (S.name ? ': ' + S.name : '')) + '"><img src="' + esc(S.photo_url) + '" alt=""></button>' : '';
    const top = logo || jump || av ? '<div class="apv-top"><div class="apv-top-in">' + (logo || av ? '<div class="apv-top-row">' + logo + av + '</div>' : '') + jump + '</div></div>' : '';
    // the last word on {{reach}}: anywhere it was not drawn as words above (a heading, a label, a caption), it becomes how to reach Tim
    // as the switches allow, or nothing; it never shows as typed, and the phone never shows with Call and Text off
    const tab = (t, n, on) => '<button type="button" class="apv-pagetab" data-apv-nav data-apv-page="' + n + '" aria-pressed="' + on + '">' + esc(t) + '</button>';
    const tabs = two ? '<div class="apv-pages no-print"' + (price ? (bare2 || !three ? '' : ' data-four') : '') + ' role="group" aria-label="Pages">' + PAGE_NAMES.slice(0, OLD_LOOK >= 17 && three ? 3 : 2).map((t, n) => bare2 && n === 1 ? '' : tab(t, n + 1, !n) + (price && !n ? tab(PRICE_PAGE, 'price', false) : '')).join('') + '</div>' : '';
    return ('<article class="apv-doc"' + (two ? ' data-on="1"' + (OLD_LOOK >= 19 ? ' data-ends' : '') : '') + (price ? ' data-priced' : '') + '>' + top + heroHtml + tabs + anchored + '</article>').replace(/\{\{reach\}\}/g, () => esc(reachText()));
  }

  /* ───────── LW3 phase C (034): comparables, the price dots and the Dunedin market report ───────── */
  // the fields of a comparable a vendor may see. Tim's private note, the source link and anything not listed here never reach the page.
  // 065: days_on_market (Tim's typed figure on a live row; the fixed figure in a sealed copy) and days_at (the date it was counted to,
  // sealed with it)
  const VENDOR_COMP = ['id', 'position', 'status', 'address', 'suburb', 'price', 'sold_on', 'listed_on', 'method', 'days_to_sell', 'days_on_market', 'days_at', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv', 'tenure', 'agency', 'sold_by_tim', 'ad_text', 'compare_text', 'compare_ticked', 'ring', 'distance_m', 'compare_step'];
  // 066: compare_step (where Tim set their home against this one) goes only with a comparison that is shown, as the sealing does; the
  // reason chips he tapped (compare_lifted, compare_held) are his alone and are never in this list
  const vendorComp = c => { const o = {}; VENDOR_COMP.forEach(k => { if (c && c[k] !== undefined) o[k] = c[k]; }); if (!cmpShown(o)) delete o.compare_step; if (adHidden(c)) delete o.ad_text; return o; };
  // 066: the vendor's tag for each step of the scale, -3 (this home well ahead) to 3 (theirs well ahead); Tim's screen shows the same words
  const EDGE_TAGS = { '-3': 'This home has a clear edge', '-2': 'This home has the edge', '-1': 'This home has a slight edge', '0': 'Much alike', '1': 'Yours has a slight edge', '2': 'Yours has the edge', '3': 'Yours has a clear edge' };
  const edgeStep = v => v != null && v !== '' && typeof v !== 'boolean' && Number.isInteger(+v) && +v >= -3 && +v <= 3 ? +v : null;
  const edgeTag = v => { const s = edgeStep(v); return s == null ? '' : EDGE_TAGS[String(s)]; };
  // 066: the issues never named in writing (Tim: building, consent and drainage), whatever words a reason chip uses (his own chips too:
  // permits, council sign-off, sewer and stormwater, piles, retaining walls, asbestos, rot and the like): the draft says only
  // that buyers allowed for some work. The same patterns as fn/prefill_shared.ts NEVER_NAMED and NEVER_HELD (a test keeps them in step). Whole words,
  // no lookbehind (older phones refuse it).
  const NEVER_NAMED = /(^|[^a-z])(buildings?|(un)?consent(s|ed|ing)?|(un)?permit(s|ted)?|non-?complian(ce|t)|complian(ce|t)|ccc|sign-?offs?|notice to fix|drain(s|ed|age|ing)?|sewers?|sewage|sewerage|septic|stormwater|leak(s|y|ing|ed)?|weather-?tight(ness)?|water (ingress|damage)|moisture|structural(ly)?|foundations?|subsid(ed|ing|ence)|flood(s|ed|ing)?(?! (with|in|of|by) ([a-z-]+ ){0,2}(light|lights|sun|sunny|sunshine|sunlight)(?![a-z]| (rain|showers?|drizzle|snow|hail|storms?)))|asbestos|meth|methamphetamine|contaminat(ed|ion)|remediat(e|ed|ion)|mould(y)?|mold(y)?|rot(s|ten|ting)?|borer|damp(ness)?|defect(s|ive)?)(?![a-z])/i;
  // a wider list for what HELD a home back only: there a catch costs nothing (the reason becomes "buyers allowed for some work"),
  // while on the lifted side and in a draft's own words these stay ("New roof", "Rewired", "Recently re-piled" are good news)
  const NEVER_HELD = /(^|[^a-z])(council (issues?|notices?|problems?|requisitions?)|requisitions?|to code|lim|soak ?holes?|gully ?traps?|plumbing|pipes?|wet basement|water (issues?|problems?)|sinking|unstable|uneven floors?|bowing|out of plumb|(land)?slips?|slip-prone|(re-?)?pil(es?|ing|ed)|(re-?)?stump(s|ed|ing)?|retaining|earthquakes?|quakes?|eqc|seismic|p-? ?lab|crack(s|ed|ing)?|illegal(ly)?|cladding|monolithic|re-?wir(e|ing|ed)|wiring|(re-?)?roof(s|ed|ing)?|builder'?s?|unauthori[sz]ed|owner-?built|diy|unlevel|out of level|(sloping|sagging|sunken) floors?|sunken|movement in|underpinn(ing|ed)|spouting|downpipes?|ponding|pooling|condensation|scrim|harditex|chimneys?|water under|wet underfloor|(un)?insur(e|ed|ance|able)|liquefaction|hazards?|erosion|inundation|tsunami|low[- ]?lying|water[- ]table|storm[- ]?surge|sea[- ]level|rock[- ]?fall)(?![a-z])/i;
  const neverHeld = x => NEVER_NAMED.test(x) || NEVER_HELD.test(x);
  // a held-back reason that is about a hazard (flooding, slips, earthquakes), the surroundings or insurance, not work on the home itself: left out of the draft, and
  // never turned into "buyers allowed for some work" (which would not be true of it). The same in fn/prefill_shared.ts.
  const HELD_OUT = /(^|[^a-z])(next door|next to|nearby|near (the |a )?(drain|stream|creek|river|sea|coast|beach|cliffs?|gully|swamp|wetland|motorway|quarry|industrial)|neighbou?r(s|ing|hood)?|across the (road|street)|over the (road|fence)|(building|construction) sites?|zones?|plains?|(earthquake|quake|seismic)[- ]?(prone|risk|zone)|hazards?|junk|rubbish|(un)?insur(e|ed|ance|able)|liquefaction|erosion|inundation|tsunami|low[- ]?lying|water[- ]table|storm[- ]?surge|sea[- ]level|rock[- ]?fall|flood(s|ed|ing)?|(land)?slips?|slip-prone|unstable(?! (retaining|walls?|chimneys?|foundations?|piles?|decks?|roofs?|floors?|stairs?|steps))|contaminated (land|soil|ground|sites?)|(apartment|commercial|office|industrial|school|church|tall|high-rise) buildings?)(?![a-z])/i;
  // what a held-back reason becomes: 'work' (only "buyers allowed for some work"), 'out' (left out), or '' (sent in soft words)
  const heldKind = x => (neverHeld(x) ? (HELD_OUT.test(x) ? 'out' : 'work') : '');
  // "Tables follow the comparables" (Tim, 30 November 2026): a hidden comparable (shown false) drops out of everything drawn from the
  // comparables: its card, its "Yours" table and chips, the price dots and their "See the figures" table, and any "Comparable N" in the
  // suburb's sales; the shown ones are numbered 1 to n. One rule, used by the live page, Tim's screens and the drawing of a sealed copy,
  // in the order appraisal_snapshot_build seals them (position, then when added, then id).
  const isShown = c => !!c && c.shown !== false && c.shown !== 'false';
  const byOrder = (a, b) => ((+a.position || 0) - (+b.position || 0)) || (String(a.created_at || '') < String(b.created_at || '') ? -1 : String(a.created_at || '') > String(b.created_at || '') ? 1 : 0)
    || (String(a.id || '') < String(b.id || '') ? -1 : String(a.id || '') > String(b.id || '') ? 1 : 0);
  const shownComps = list => (list || []).filter(isShown);
  const compsInOrder = list => (list || []).filter(Boolean).slice().sort(byOrder);
  const STATUS_WORDS = { sold: 'Sold', listed: 'On the market', context: 'For context only, not comparable' };
  /* ───────── 065, look 11: homes for sale now (Tim, December 2026) ───────── */
  // the two groups, in place of the one mixed list: "Recent sales" (sold and for-context homes) then "For sale now" (listed homes), each
  // in Tim's order. Numbering runs straight through, sold first, and everything numbered from the comparables uses the same numbers.
  // A copy sealed at look 10 or below keeps its one list exactly as sealed.
  const FOR_SALE = 'For sale now', SALES_HEADING = 'Recent sales';
  const SALES_LEDE = 'Homes like yours that have sold, and what buyers paid.';
  const FOR_SALE_LEDE = 'Homes a buyer could choose in place of yours today. They show how each is being marketed, not what it will sell for.';
  // sold and for-context first, then listed, each keeping the order it came in (a stable split: the list is already in Tim's order)
  const grouped = list => { const l = (list || []).filter(Boolean); return l.filter(c => c.status !== 'listed').concat(l.filter(c => c.status === 'listed')); };
  // the marketing methods Tim picks from for a home for sale; true: the method carries the advertised price
  const LIST_METHODS = [['Enquiries over', true], ['Asking price', true], ['Offers over', true], ['By negotiation', false], ['Deadline sale', false], ['Auction', false], ['Tender', false]];
  // a method that never shows a price, even when one is stored: the listed no-price methods, and his own words that say the same
  // ("Tenders close 12 December", "For sale by negotiation", "P.O.A.", "Set date of sale"). "Negotiable" and "Deadline" count only when
  // they lead, so "Asking price, negotiable" and "No deadline, enquiries over" keep their price. No lookbehind: older phones refuse it.
  const NO_PRICE = /^(negotiable|deadline)(?![a-z])|(^|[^a-z])(negotiation|by neg|auctions?|tenders?|deadline sale|by deadline|set (sale )?date|price on (request|application)|p\.?o\.?a\.?|expressions? of interest|e\.?o\.?i\.?)(?![a-z])/i;
  // spaces and line breaks inside the words are squeezed first, as the card's line does, so the card, the graph and the editor agree
  const noPrice = m => NO_PRICE.test(String(m || '').replace(/\s+/g, ' ').trim());
  // one of the listed methods that carry a price (Enquiries over, Asking price, Offers over), with no price given: the words alone would
  // read as half a sentence, so the card leaves the line out and the checker asks Tim for the price
  const pricedMethod = m => LIST_METHODS.some(x => x[1] && x[0].toLowerCase() === String(m || '').replace(/\s+/g, ' ').trim().toLowerCase());
  const needsPrice = c => !!c && c.status === 'listed' && pricedMethod(c.method) && !(c.price > 0);
  // the large line of a for-sale card: the method, with the advertised price where the method carries one
  function forSaleLine(c) {
    const m = String((c && c.method) || '').replace(/\s+/g, ' ').trim(), p = c && c.price > 0 ? +c.price : 0;
    if (m && noPrice(m)) return m;
    if (!m) return p ? 'Asking price ' + dollars(p) : 'Price on request';
    if (!p && pricedMethod(m)) return '';
    return p && m.indexOf('$') < 0 ? m + ' ' + dollars(p) : m;
  }
  // days on the market: Tim's typed figure, else from the listing date to the appraisal's date, never negative; null when neither is known
  const dayNum = d => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(d || '')); return m ? Date.UTC(+m[1], +m[2] - 1, +m[3]) / 864e5 : null; };
  const typedDays = v => v != null && v !== '' && typeof v !== 'boolean' && isFinite(+v) && +v >= 0 ? Math.round(+v) : null;
  function daysOnMarket(c, at) {
    const t = typedDays(c && c.days_on_market); if (t != null) return t;
    const a = dayNum(c && c.listed_on), b = dayNum(at);
    return a == null || b == null ? null : Math.max(0, Math.round(b - a));
  }
  // the line under it: "Listed 20 November 2026, 26 days on the market at 16 December 2026". sealed: the figure and its date as sealed
  // (065 appraisal_snapshot_build fixes them), never worked out again, so a copy never changes as days pass.
  function forSaleWhen(c, at, sealed) {
    const d = sealed ? typedDays(c.days_on_market) : daysOnMarket(c, at), on = sealed ? (isoDay(c.days_at) || at) : at;
    return [c.listed_on ? 'Listed ' + longDate(c.listed_on) : '', d != null && on ? d + (d === 1 ? ' day' : ' days') + ' on the market at ' + longDate(on) : ''].filter(Boolean).join(', ');
  }
  const RINGS = [['suburb', 'Same suburb'], ['750m', 'Within 750 m'], ['1500m', 'Within 1.5 km'], ['further', 'Further afield']];
  const ringWords = k => (RINGS.find(r => r[0] === k) || [])[1] || '';
  const km = m => m >= 1000 ? (Math.round(m / 100) / 10).toString() + ' km' : Math.round(m) + ' m';
  const num1 = v => (Math.round(+v * 10) / 10).toLocaleString('en-NZ');
  // a quote from a listing: plain text, drawn escaped, with its line breaks. Never markup, never an instruction.
  const quote = t => esc(t).replace(/\n{2,}/g, '</p><p>').replace(/\n/g, '<br>');
  // what a vendor reads of the advertisement wording: only if it passes the wording rules (another agency's "as is" is never shown)
  // 091: and only while Tim hasn't hidden it (his tick on the comparable; a hidden one is never sealed either)
  const adHidden = c => !!c && (c.ad_hidden === true || c.ad_hidden === 'true');
  const adShown = c => !!String((c && c.ad_text) || '').trim() && !adHidden(c) && !wordingProblem(c.ad_text);
  // 091: the words in an advertisement about building, consent, drainage or a hazard, for the flag on Tim's screen only (never a vendor's):
  // the advertisement still shows. NEVER_NAMED, and these for hazards and council records. [] when there are none; at most five, as written.
  const AD_FLAG = /(^|[^a-z])(hazards?|landslips?|land slips?|slip-prone|slippage|earthquakes?|eqc|seismic|liquefaction|erosion|inundation|tsunami|low[- ]?lying|water[- ]table|storm[- ]?surge|sea[- ]level|rock[- ]?fall|unstable|lim|code compliance|requisitions?|unauthori[sz]ed|re-?clad(ding)?|monolithic|re-?pil(ed|ing))(?![a-z])/i;
  const adFlag = t => { const out = []; [NEVER_NAMED, AD_FLAG].forEach(re => { const g = new RegExp(re.source, 'gi'); let m; while ((m = g.exec(String(t || '')))) { const w = m[2].toLowerCase(); if (!out.includes(w)) out.push(w); } }); return out.slice(0, 5); };
  const cmpShown = c => !!(c && c.compare_ticked && String(c.compare_text || '').trim());
  // one comparable, laid out as in the sample: the photos on the left (above, on a phone), and beside them its status, the address, the
  // price in large type, how and when it sold, its figures as a table, and how near it is; then the advertisement and how it compares.
  // The "Yours" column (Tim, 28 November 2026; 30 November 2026: "the properties are being compared on bathrooms, and little else. I would
  // like to have bedrooms and living spaces included, at minimum"): with the vendor's own figures (ev.subject, APPR.subjectOf), the table
  // has Bedrooms, Bathrooms, Living areas, Floor area, Land and Rating valuation, in that order. A row shows when either home has that
  // figure; the one not known shows a dash, never 0. The tags say where they differ. With no figures of theirs at all, the card shows this
  // home's alone. CMP_ROWS: [label, key]; the same key on both sides.
  const CMP_ROWS = [['Bedrooms', 'bedrooms'], ['Bathrooms', 'bathrooms'], ['Living areas', 'living_areas'], ['Floor area', 'floor_m2'], ['Land', 'land_m2'], ['Rating valuation', 'cv']];
  const NOT_KNOWN = '-';
  // 117 (Tim, 28 December 2026: "important property features for comparing in appraisals: property tenure"; look 15): how each home is owned, the
  // table's last row. The sellers' own shows whatever it is. The one line each kind opens when tapped is Tim's approved wording, word for word;
  // none says one kind is better. Company share has no approved line, so it is shown and not tapped.
  const TENURES = ['Freehold', 'Cross-lease', 'Unit title', 'Leasehold', 'Company share'];
  const TENURE_WORDS = {
    'Freehold': 'The owner has the land and the home on it. It is the most common kind of ownership in New Zealand.',
    'Cross-lease': 'The owner has a share of the land with the other owners, and leases their own home, usually for 999 years. Changes to a home often need the other owners to agree, which can protect everyone.',
    'Unit title': 'The owner has their own unit and shares the common areas with the other owners. A body corporate usually looks after shared costs, insurance and upkeep.',
    'Leasehold': 'Someone else owns the land, and the owner of the home pays them rent for it.' };
  // one of ours from a value on file: his own pick, or the land records' word for it ("Cross Lease", "Unit"). '' for anything else, never a guess.
  // fn/prefill_shared.ts tenureName, case for case
  const tenureName = v => ({ 'freehold': 'Freehold', 'crosslease': 'Cross-lease', 'unit': 'Unit title', 'unittitle': 'Unit title', 'leasehold': 'Leasehold', 'companyshare': 'Company share' })[String(v == null ? '' : v).toLowerCase().replace(/[^a-z]/g, '')] || '';
  // it favours the sellers: theirs is freehold and this one is known not to be
  const tenureUp = (c, Y) => tenureName(Y && Y.tenure) === 'Freehold' && !!tenureName(c && c.tenure) && tenureName(c.tenure) !== 'Freehold';
  // wording that mentions freehold when that no longer favours the sellers (either home's tenure changed since): one for Tim to read again
  const tenureStale = (c, Y) => /\bfreehold\b/i.test(String((c && c.compare_text) || '')) && !!tenureName(c.tenure) && !tenureUp(c, Y);
  // Tim's private note beside a comparable (never on a seller's page): the difference, then a line for each kind that needs a look
  const TENURE_NOTES = {
    'Cross-lease': 'Some buyers see it as lesser, but it can protect owners too. Check the flats plan matches what is there today.',
    'Unit title': 'Can go either way. Ask if there is a working body corporate, then about its insurance, budget, maintenance plan, and any big work coming that every owner would pay for. If none has been set up, treat that as a risk.',
    'Leasehold': 'Ask about the ground rent, the next rent review and how long the lease has left.' };
  function tenureNote(theirs, yours) {
    const o = tenureName(theirs), y = tenureName(yours), low = t => t.toLowerCase();
    const say = !o && !y ? 'Tenure isn\'t known for either home, so the row is left off.' : !o ? 'Pick the tenure for this home. Until then the sellers see a dash.'
      : !y ? 'Tenure isn\'t on the sellers\' property file yet. Add it there and it fills every card.' : o === y ? 'Both homes are ' + low(y) + '. Nothing to weigh up.'
        : y === 'Freehold' ? 'This home is ' + low(o) + ' and theirs is freehold. Weigh that when you set the scale.'
          : 'This home is ' + low(o) + ' and theirs is ' + low(y) + '. The wording leaves this out. You may want to raise it in person.';
    return { say, lines: Array.from(new Set([o, y])).filter(t => TENURE_NOTES[t]).map(t => t + ': ' + TENURE_NOTES[t]) };
  }
  // o (look 11 on): { at: the appraisal's date, sealed: a sealed copy }; a for-sale home then shows its method and days on the market
  function compCard(c, i, photos, subject, o) {
    const st = STATUS_WORDS[c.status] ? c.status : 'sold', fs = OLD_LOOK >= 11 && st === 'listed';
    const price = fs ? forSaleLine(c) : c.price > 0 ? (st === 'listed' ? 'Asking ' : '') + dollars(c.price) : (st === 'listed' ? (c.method || 'Price on request') : '');
    const when = fs ? forSaleWhen(c, (o && o.at) || '', !!(o && o.sealed)) : st === 'listed' ? (c.listed_on ? 'On the market since ' + longDate(c.listed_on) : '') : (c.sold_on ? 'Sold ' + longDate(c.sold_on) : '');
    const how = (fs ? [when, c.agency] : [when, st === 'listed' && !(c.price > 0) ? '' : c.method, c.days_to_sell != null && st !== 'listed' ? 'sold in ' + c.days_to_sell + ' days' : '', c.agency]).filter(x => String(x || '').trim());
    const Y = subject && Object.keys(subject).length ? subject : null;
    const fmt = { bedrooms: v => String(+v), bathrooms: v => num1(v), living_areas: v => String(+v), floor_m2: v => num1(v) + ' m²', land_m2: v => num1(v) + ' m²', cv: v => dollars(v) };
    // a figure is known when it is a number: a count may be 0 (a studio has no bedroom), a size or a value must be above 0
    const val = (o, k) => { const v = o && o[k]; if (v == null || v === '' || typeof v === 'boolean' || !isFinite(+v) || +v < 0) return ''; return COUNTS.includes(k) || +v > 0 ? fmt[k](v) : ''; };
    const all = CMP_ROWS.map(([label, k]) => [label, val(c, k), Y ? val(Y, k) : '', k]);
    const rows = (Y ? all.filter(x => x[1] || x[2]) : all.filter(x => x[1])).map(x => [x[0], x[1] || NOT_KNOWN, x[2] || NOT_KNOWN, x[3], !x[1], !x[2]]);
    const ten = OLD_LOOK >= 15 ? [tenureName(c.tenure), Y ? tenureName(Y.tenure) : ''] : ['', ''];
    if (ten[0] || ten[1]) rows.push(['Tenure', ten[0] || NOT_KNOWN, ten[1] || NOT_KNOWN, 'tenure', !ten[0], !ten[1]]);
    const cell = (r, i) => r[3] === 'tenure' && TENURE_WORDS[r[i]] ? '<button type="button" class="apv-ten-b" data-ten="' + esc(r[i]) + '" aria-expanded="false">' + esc(r[i]) + '</button>' : esc(r[i]);
    const tags = (Y ? diffTags(c, Y) : []).concat(OLD_LOOK >= 15 && tenureUp(c, Y) ? [['Yours is freehold', true]] : []);
    const near = [ringWords(c.ring), c.distance_m != null ? km(c.distance_m) + ' away' : ''].filter(Boolean).join(', ');
    const car = carousel((photos || []).filter(p => p && p.url).map((p, k, a) => ({ url: p.url, alt: 'Photo ' + (k + 1) + ' of ' + a.length + ', ' + c.address })), 'Photos of ' + c.address);
    const body = '<div class="apv-comp-body"><header class="apv-comp-h">'
      + '<p class="apv-comp-tags"><span class="apv-comp-n" aria-hidden="true">' + (i + 1) + '</span><span class="apv-tag st-' + st + '">' + esc(fs ? FOR_SALE : STATUS_WORDS[st]) + '</span>' + (c.sold_by_tim ? '<span class="apv-tag tim">Sold by Tim</span>' : '') + (near ? '<span class="apv-tag near">' + esc(near) + '</span>' : '')
        // 066 (look 12): where Tim set their home against this one, only beside wording the vendor reads
        + (OLD_LOOK >= 12 && cmpShown(c) && edgeTag(c.compare_step) ? '<span class="apv-tag edge" data-step="' + edgeStep(c.compare_step) + '">' + esc(edgeTag(c.compare_step)) + '</span>' : '') + '</p>'
      + '<h3>' + esc(c.address) + '</h3></header>'
      + (price ? '<p class="apv-comp-price">' + esc(price) + '</p>' : '') + (how.length ? '<p class="apv-comp-how">' + esc(how.join(', ')) + '</p>' : '')
      + (rows.length ? '<table class="apv-cmp-tbl' + (Y ? ' yours' : '') + '"><thead><tr><th scope="col"><span class="apv-sr">Figure</span></th><th scope="col">This home</th>' + (Y ? '<th scope="col">Yours</th>' : '') + '</tr></thead><tbody>'
        + rows.map(r => '<tr data-row="' + esc(r[3]) + '"><td>' + esc(r[0]) + '</td><td' + (Y ? (r[4] ? ' class="na"' : '') : ' class="d"') + '>' + (r[4] ? '<span aria-hidden="true">' + NOT_KNOWN + '</span><span class="apv-sr">Not known</span>' : cell(r, 1)) + '</td>'
          + (Y ? '<td class="d' + (r[5] ? ' na' : '') + '">' + (r[5] ? '<span aria-hidden="true">' + NOT_KNOWN + '</span><span class="apv-sr">Not known</span>' : cell(r, 2)) + '</td>' : '') + '</tr>').join('') + '</tbody></table>' : '') + (ten.some(t => TENURE_WORDS[t]) ? '<p class="apv-ten-x no-print" role="status" hidden></p>' : '')
      + (tags.length ? '<p class="apv-dtags">' + tags.map(t => '<span class="apv-dtag' + (t[1] ? ' up' : '') + '">' + esc(t[0]) + '</span>').join('') + '</p>' : '')
      + '</div>';
    return '<article class="apv-comp' + (st === 'context' ? ' ctx' : '') + '" data-comp="' + esc(c.id) + '" data-n="' + (i + 1) + '" data-st="' + (st === 'listed' ? 'listed' : 'sold') + '">'
      + (car ? '<div class="apv-two">' + car + body + '</div>' : body)
      + (adShown(c) && reachPlain(c.ad_text).trim() ? '<div class="apv-ad"><h4>How it was advertised</h4><blockquote><p>' + quote(reachPlain(c.ad_text)) + '</p></blockquote></div>' : '')
      + (cmpShown(c) && reachPlain(c.compare_text).trim() ? '<div class="apv-cmp"><h4>How it compares with yours</h4><p>' + quote(reachPlain(c.compare_text)) + '</p></div>' : '') + '</article>';
  }
  // where the two homes differ, from the figures alone: "Yours has 1 more bedroom", "This one has 38 m² more land" (sizes within 8 m² and
  // values within $10,000 are left alone, as the sample does). [text, true when it is in favour of theirs]
  function diffTags(c, Y) {
    const known = v => v != null && v !== '' && typeof v !== 'boolean' && isFinite(+v);
    const out = [], d = (k, unit, small, one, many) => { if (!(known(c[k]) && known(Y[k]))) return; const x = Math.round((+Y[k] - +c[k]) * 10) / 10, a = Math.abs(x);
      if (a < small || (!COUNTS.includes(k) && !(+c[k] > 0))) return; const what = unit ? num1(a) + ' ' + unit + ' more ' + one : a + ' more ' + (a === 1 ? one : many);
      out.push([(x > 0 ? 'Yours has ' : 'This one has ') + what, x > 0]); };
    d('bedrooms', '', 1, 'bedroom', 'bedrooms'); d('bathrooms', '', 1, 'bathroom', 'bathrooms'); d('living_areas', '', 1, 'living area', 'living areas'); d('land_m2', 'm²', 8, 'land'); d('floor_m2', 'm²', 8, 'floor area');
    return out;
  }
  // the vendor's own figures for the "Yours" column: bedrooms only from Tim's room calls (FVC.bedrooms), never a value from Relab, the
  // rating valuation only when Tim has said it may show (setup.showCv). fn/prefill_shared.ts yoursOf, case for case.
  // 042 (Tim, 30 November 2026): living areas from the property profile's living_dining count ("Living and dining areas", the one fact
  // on the property record), and bedrooms, when Tim hasn't called the rooms, from the profile's chosen pBed (028: only ever his own
  // entry is chosen; never Relab's), so the subject's facts are read from the one property record, as bathrooms are.
  const YOURS_KEYS = { pBath: 'bathrooms', living_dining: 'living_areas', pFloor: 'floor_m2', pLand: 'land_m2', pYear: 'year_built', garaging: 'garaging', parking_spaces: 'parking', capital_value: 'cv', title_type: 'tenure' };
  const COUNTS = ['bedrooms', 'bathrooms', 'living_areas'];
  const YOURS_NUM = ['bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv', 'year_built', 'parking'];
  const cleanV = (s, max) => String(s == null ? '' : s).replace(/\s*[\u2014\u2013]\s*/g, ', ').replace(/[<>]/g, '').replace(/\s+/g, ' ').trim().slice(0, max);
  function subjectOf(facts, rooms, showCv) {
    const out = {};
    const L = (rooms || []).filter(r => r && !r.archived), n = L.filter(r => r.tim_class === 'bedroom').length;
    const beds = n > 0 ? n : L.some(r => r.base === 'bedroom' && !r.tim_class) ? null : L.some(r => r.base === 'bedroom' || r.tim_class) ? 0 : null;
    if (beds != null) out.bedrooms = beds;
    else { const b = (facts || []).find(x => x && x.key === 'pBed' && x.value_id && x.source !== 'relab'), n0 = b ? Number(String(b.display || b.value).trim()) : NaN;
      if (b && Number.isInteger(n0) && n0 >= 0 && n0 <= 50) out.bedrooms = n0; }
    Object.entries(YOURS_KEYS).forEach(([k, name]) => {
      if (k === 'capital_value' && !showCv) return;
      const f = (facts || []).find(x => x && x.key === k && x.value_id && x.source !== 'relab'); if (!f) return;
      const v = cleanV(f.display || (Array.isArray(f.value) ? f.value.join(', ') : f.value), 120); if (!v || /^(unknown|n\/?a|none|-)$/i.test(v)) return;
      if (name === 'tenure') { if (tenureName(v)) out.tenure = tenureName(v); return; }
      const num = Number(String(v).replace(/[$,\s]|m²|m2/g, ''));
      out[name] = YOURS_NUM.includes(name) && isFinite(num) && (num > 0 || (COUNTS.includes(name) && num === 0)) ? num : v;
    });
    return out;
  }
  // "Everything that sold in {suburb} last month" (Tim, 28 November 2026): every sale held for the suburb and that month, not only the
  // comparables, with the month's totals above. Full street addresses (Tim: REINZ figures are provided to members for this purpose).
  // s: { suburb, month: 'YYYY-MM', rows: market_sales rows }. Comparables that appear in it are marked. No sale held: nothing drawn.
  //
  // The past year (Tim, 29 November 2026: "this is not a handy metric. it is much better, as a whole for all appraisals, to do this for
  // the past year"), and suburbs Tim joins as one suburb (Tim, 29 November 2026; suburb_groups mode one_suburb, his data, never in code).
  // s (new shape): { suburb, suburbs: [the suburb first, then the joined ones], area: their names in words, from, to: 'YYYY-MM-DD', rows }.
  // The old shape { suburb, month, rows } (a copy sealed before 039, should one exist) still draws the old way. Rows newest first; on
  // screen the newest SUB_SCREEN, then "Show all {n} sales"; print shows every row.
  const SUB_SCREEN = 10;
  // the window: today in New Zealand less 12 calendar months (clamped to the month's end, as PostgreSQL's date - interval '12 months'
  // does: 29 February gives 28 February), to today, both included
  function pastYear(today) {
    const t = String(today || ''), y = +t.slice(0, 4) - 1, m = +t.slice(5, 7), d = +t.slice(8, 10);
    const last = new Date(Date.UTC(y, m, 0)).getUTCDate();
    return { from: y + '-' + String(m).padStart(2, '0') + '-' + String(Math.min(d, last)).padStart(2, '0'), to: t.slice(0, 10) };
  }
  // how a suburb's name is matched, exactly as 039 ap_suburb_name: spaces, tabs, line breaks and non-breaking spaces run together as
  // one space, then trimmed (only those: JavaScript's own trim() takes more, which the database wouldn't)
  const suburbName = x => String(x == null ? '' : x).replace(/[ \t\n\r\f\v\u00a0]+/g, ' ').replace(/^ | $/g, '');
  // the appraisal's suburb and every suburb joined with it in a one-suburb group: its own spelling first, the rest alphabetical (case
  // ignored), each once, as migration 039 appraisal_suburb_sales lists them (the database does this for the page; kept here for tests)
  // 095: one spelling per suburb, exactly as 068 report_suburb: "St Clair", "St. Clair" and "Saint Clair" are all "Saint Clair". The database
  // files and finds sales by it; this is the page's own copy, for the few places that compare suburb names here (one list of cases runs
  // through both: tests/data-care.test.js and data-care-rollback.sql). Never used on what a sealed copy shows.
  const oneSuburb = x => suburbName(x).replace(/^(st\.?|saint)\s+/i, 'Saint ');
  function joinedSuburbs(suburb, groups) {
    const low = x => oneSuburb(x).toLowerCase(), own = oneSuburb(suburb); if (!own) return [];
    const seen = new Set([low(own)]), rest = [];
    const by = (a, b) => (String(a || '') < String(b || '') ? -1 : String(a || '') > String(b || '') ? 1 : 0);
    // groups by name, then id (a suburb in two groups takes the first group's spelling, as 039's distinct on)
    (groups || []).filter(g => g && g.mode === 'one_suburb' && (g.suburbs || []).some(x => low(x) === low(own))).sort((a, b) => by(a.name, b.name) || by(a.id, b.id))
      .forEach(g => (g.suburbs || []).forEach(x => { const k = low(x); if (k && !seen.has(k)) { seen.add(k); rest.push(oneSuburb(x)); } }));
    return [own].concat(rest.sort((a, b) => (low(a) < low(b) ? -1 : low(a) > low(b) ? 1 : 0)));
  }
  // "A", "A and B", "A, B and C"
  const areaName = list => { const l = (list || []).filter(Boolean); return l.length < 2 ? (l[0] || '') : l.slice(0, -1).join(', ') + ' and ' + l[l.length - 1]; };
  // the sales the "Every home sold in" table draws, in any order; none when the table is off or empty
  const suburbRows = s => (String((s && s.suburb) || '').trim() ? s.rows || [] : []).filter(r => r && +r.price > 0 && r.sold_on);
  // is this suburb sale the comparable's own sale? The same address, and the same price or a date within three months (a home that sold
  // twice in the year, or sold and is for sale again, keeps its other sale)
  const ownSale = (c, r) => c.status !== 'listed' && +c.price > 0 && !!isoDay(c.sold_on) && !!c.address && (String(c.address).replace(/\s+/g, ' ').trim().toLowerCase() === String(r.address || '').replace(/\s+/g, ' ').trim().toLowerCase() || addrSame(c.address, r.address))
    && (+c.price === +r.price || Math.abs(Date.parse(isoDay(c.sold_on)) - Date.parse(isoDay(r.sold_on))) <= 92 * 864e5);
  function suburbSales(s, comps) {
    const old = !(s && s.to);
    const byDate = (a, b) => (a.sold_on < b.sold_on ? -1 : a.sold_on > b.sold_on ? 1 : 0);
    // newest first; sales on the same day by address, then price, so the live page and the sealed copy list them alike
    const newest = (a, b) => -byDate(a, b) || (String(a.address || '') < String(b.address || '') ? -1 : String(a.address || '') > String(b.address || '') ? 1 : 0) || (+a.price - +b.price);
    const rows = ((s && s.rows) || []).filter(r => r && +r.price > 0 && r.sold_on).slice().sort(old ? byDate : newest);
    if (!rows.length || !String((s && s.suburb) || '').trim()) return '';
    const pr = rows.map(r => +r.price).sort((a, b) => a - b), med = a => a.length % 2 ? a[(a.length - 1) / 2] : Math.round((a[a.length / 2 - 1] + a[a.length / 2]) / 2);
    const days = rows.map(r => r.days_to_sell).filter(x => x != null && isFinite(+x)).map(Number).sort((a, b) => a - b);
    const area = old ? s.suburb : (String(s.area || '').trim() || s.suburb), to = old ? '' : monthYear(s.to);
    const month = old ? monthYear(s.month + '-01') : '';
    const same = (a, b) => String(a || '').replace(/\s+/g, ' ').trim().toLowerCase() === String(b || '').replace(/\s+/g, ' ').trim().toLowerCase();
    const compOf = r => (comps || []).findIndex(c => c && c.address && (same(c.address, r.address) || addrSame(c.address, r.address)));
    const totals = [['Homes sold', String(rows.length)], ['Median sale price', dollars(med(pr))], ['Lowest to highest', dollars(pr[0]) + ' to ' + dollars(pr[pr.length - 1])]].concat(days.length ? [['Median days to sell', String(med(days))]] : []);
    const head = ['Sold', 'Address', 'Price', 'Bedrooms', 'Bathrooms', 'Floor', 'Land', 'Days to sell'];
    const cut = !old && rows.length > SUB_SCREEN;
    // homes only since 040 (Tim, 30 November 2026: "Agreed, res homes only"), so the heading and source say homes
    return '<section class="apv-suburb"><h2>' + esc(old ? 'Everything that sold in ' + area + ' last month' : 'Every home sold in ' + area + ' in the past year') + '</h2>'
      + '<p class="apv-lede">' + esc('Every home sold in ' + area + (old ? ' in ' + month : ' in the 12 months to ' + to) + (OLD_LOOK < 5 ? ', not only the ones I picked above,' : ', not only the comparables above,') + ' so you can see the whole picture.') + '</p>'
      + '<div class="mk-tiles apv-sub-tiles">' + totals.map(([k, v]) => '<div class="mk-tile"><div class="k">' + esc(k) + '</div><div class="v">' + esc(v) + '</div><div class="s">' + esc(old ? month : 'Past 12 months') + '</div></div>').join('') + '</div>'
      + '<table class="apv-tbl apv-sub-tbl"><thead><tr>' + head.map(h => '<th scope="col">' + esc(h) + '</th>').join('') + '</tr></thead><tbody>'
      + rows.map((r, i) => { const ci = compOf(r), cls = [ci >= 0 ? 'apv-sub-comp' : '', cut && i >= SUB_SCREEN ? 'apv-sub-more' : ''].filter(Boolean).join(' ');
        return '<tr' + (cls ? ' class="' + cls + '"' : '') + (ci >= 0 ? ' data-comp-n="' + (ci + 1) + '"' : '') + '>' + [longDate(r.sold_on), r.address || '', dollars(r.price), r.bedrooms != null ? String(r.bedrooms) : '', r.bathrooms != null ? num1(r.bathrooms) : '',
        r.floor_m2 ? num1(r.floor_m2) + ' m²' : '', r.land_m2 ? num1(r.land_m2) + ' m²' : '', r.days_to_sell != null ? String(r.days_to_sell) : ''].map((v, j) => '<td data-h="' + esc(head[j]) + '">' + (j === 1 && ci >= 0 ? '<span class="apv-tag near">Comparable ' + (ci + 1) + '</span> ' : '') + esc(v) + '</td>').join('') + '</tr>'; }).join('')
      + '</tbody></table>'
      + (cut ? '<div class="toolbar no-print"><button type="button" class="btn ghost apv-sub-all" data-apv-suball>' + esc('Show all ' + rows.length + ' sales') + '</button></div>' : '')
      + '<p class="apv-note">' + esc('Source: ' + (rows.some(r => r.source === 'other') ? 'published sales figures' : 'REINZ') + ', ' + (old ? 'sales' : 'home sales') + ' recorded for ' + area + ' in ' + (old ? month : 'the 12 months to ' + to) + '.') + '</p></section>';
  }
  // The market charts never show Tim's range (Tim, 28 November 2026). The price evidence (Tim, 30 November 2026, superseding the 28th):
  // from look 4 a scatter, price up the side and date along the bottom, with the appraisal's range shaded across it (MKT.scatter). A
  // copy sealed at look 3 or before keeps the numbered dots along one price line, with no range, exactly as it was sealed (MKT.dots).
  // An on-the-market home with no listing date sits at the appraisal's own date (sealed with it), so the sealed copy draws the same.
  const isoDay = d => { const m = /^(\d{4}-\d{2}-\d{2})/.exec(String(d || '')); return m ? m[1] : ''; };
  // full: { open } gives the price evidence graph alone, at full size, for the viewer (evidenceFull below)
  function evidence(ev, f, rec, full) {
    const chartRanges = [];
    // 065 (look 11): sold and for-context homes first, then the homes for sale now, so every number below (cards, dots and squares, the
    // figures table, "Comparable N" in the suburb's sales) runs straight through in that order
    const two = OLD_LOOK >= 11;
    const comps = (two ? grouped : x => x)(shownComps(ev.comps).map(vendorComp));
    const scat = OLD_LOOK >= 4;
    // 089 (look 13): the suburb's other sales, the same rows as the "Every home sold in" table, each a pale dot; a sale that is also a
    // comparable on the graph is drawn once, as its numbered dot
    const ss = ev.suburbSales, others = OLD_LOOK >= 13 && ss && ss.to ? suburbRows(ss).filter(r => !comps.some(c => ownSale(c, r))).map(r => ({ price: r.price, date: isoDay(r.sold_on), label: r.address || '' })) : [];
    const pale = OLD_LOOK >= 13 ? { near: true, others: { rows: others, area: String((ss && (ss.area || ss.suburb)) || '').trim() } } : {};
    const today = isoDay(rec && rec.prepared_on) || new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
    const dateOf = c => c.status === 'listed' ? isoDay(c.listed_on) || today : isoDay(c.sold_on);
    const whenOf = c => c.status === 'listed' ? (c.listed_on ? 'listed ' + longDate(c.listed_on) : two ? 'for sale now' : 'on the market now') : (c.sold_on ? longDate(c.sold_on) : '');
    // look 11: a home for sale by a method that carries no price (deadline sale, auction, tender, by negotiation) has no square
    const priceOf = c => two && c.status === 'listed' && noPrice(c.method) ? null : c.price;
    const pts = comps.map((c, i) => ({ n: i + 1, price: priceOf(c), status: c.status, label: c.address, when: scat ? whenOf(c) : c.status === 'listed' ? (c.listed_on ? 'listed ' + longDate(c.listed_on) : '') : (c.sold_on ? longDate(c.sold_on) : ''), date: dateOf(c) }));
    const sr = ((f && f.ranges) || []).filter(r => r && +r.low > 0 && +r.high > +r.low);
    const dots = !window.MKT || !comps.length ? '' : scat ? window.MKT.scatter(pts, sr, Object.assign(two ? { listed: FOR_SALE } : {}, pale, full ? { big: true, open: full.open } : {})) : window.MKT.dots(pts, chartRanges, { oldWords: OLD_LOOK < 2, open: !!(full && full.open) });
    if (full) return dots;
    const sold = comps.filter(c => c.status !== 'listed'), listed = comps.filter(c => c.status === 'listed');
    const nPrice = comps.filter(c => !(priceOf(c) > 0) || (scat && !dateOf(c))).length;
    const num = c => comps.indexOf(c);
    const market = ev.market && window.MKT ? window.MKT.report(ev.months || [], chartRanges, { area: ev.area }) : '';
    let h = '';
    if (comps.length) {
      // the price dots only when at least one comparable has a price to plot (Tim, 28 November 2026: nothing to show, no section)
      if (dots) h += '<h2>The price evidence at a glance</h2>' + evLede(sold, listed, two) + '<div class="apv-card">' + dots
        + (nPrice ? '<p class="apv-note">' + (nPrice === 1 ? 'One comparable has' : nPrice + ' comparables have') + (scat ? ' no price or date to show, so ' : ' no price to show, so ') + (nPrice === 1 ? 'it isn\'t' : 'they aren\'t') + ' on the chart.</p>' : '')
        + '<p class="apv-note no-print">Tap a ' + (others.length ? 'numbered ' : '') + 'dot to see the home.</p></div>';
      // the sample's line: on a phone you swipe, on a bigger screen you use the arrows; with no photos at all, nothing about photos
      const anyPh = comps.some(c => ((ev.photos || {})[c.id] || []).some(x => x && x.url));
      if (two) {
        // look 11: "Recent sales" then "For sale now", each only when it has a home, the same card in both; the photo line once, under the first
        const o = { at: today, sealed: !!(rec && rec.look) };
        const swipe = anyPh ? '<p class="apv-note no-print"><span class="apv-narrow">Swipe through each home\'s photos</span><span class="apv-wide">Use the arrows to see each home\'s photos</span> and see how it measures up, line by line.</p>' : '';
        const grp = (key, head, lede, list, first) => list.length ? '<h2>' + esc(head) + '</h2><p class="apv-lede">' + esc(lede) + '</p>' + (first ? swipe : '')
          + '<div class="apv-comps" data-group="' + key + '">' + list.map(c => compCard(c, num(c), (ev.photos || {})[c.id], ev.subject, o)).join('') + '</div>' : '';
        h += grp('sold', SALES_HEADING, SALES_LEDE, sold, true) + grp('listed', FOR_SALE, FOR_SALE_LEDE, listed, !sold.length);
      } else {
      // the sample's one list of sales and listings, in Tim's order, with All, Sold and On the market to narrow it when there are both
      const both = sold.length && listed.length;
      h += '<h2>Sales and current listings</h2>' + (anyPh ? '<p class="apv-lede no-print"><span class="apv-narrow">Swipe through each home\'s photos</span><span class="apv-wide">Use the arrows to see each home\'s photos</span> and see how it measures up, line by line.</p>' : '<p class="apv-lede">See how each home measures up, line by line.</p>')
        + (both ? '<div class="apv-filters no-print" role="group" aria-label="Show"><button type="button" class="apv-chip on" data-apv-nav data-apv-f="all" aria-pressed="true">All</button><button type="button" class="apv-chip" data-apv-nav data-apv-f="sold" aria-pressed="false">Sold</button><button type="button" class="apv-chip" data-apv-nav data-apv-f="listed" aria-pressed="false">On the market</button></div>' : '')
        + '<div class="apv-comps">' + comps.map(c => compCard(c, num(c), (ev.photos || {})[c.id], ev.subject)).join('') + '</div>';
      }
    }
    // the order Tim asked for (28 November 2026): the comparables, the market, then everything that sold in the suburb last month, then
    // the opinion of price
    const sub = suburbSales(ev.suburbSales, comps);
    // the heading follows the area charted: "The Dunedin market" by default, or the area Tim chose (setup.marketArea)
    if (market) h += '<h2>' + esc('The ' + (window.MKT.pickArea(ev.months || [], ev.area) || 'Dunedin') + ' market') + '</h2>' + market;
    h += sub;
    return h ? '<section class="apv-evidence">' + h + '</section>' : '';
  }
  // the price evidence graph alone at full size, drawn in the copy's own look (every look, as render does); '' when there is none
  function evidenceFull(rec, ev, o) {
    const was = OLD_LOOK; OLD_LOOK = rec && rec.look >= 1 && rec.look < LOOK ? Math.floor(rec.look) : LOOK;
    try { return evidence(ev, (rec && rec.fields) || {}, rec, o || {}); } finally { OLD_LOOK = was; }
  }
  // the line under "The price evidence at a glance": how many sold, between which prices, since when, and how many are on the market.
  // Only figures the comparables hold; a sale with no price or date is simply not counted in that part.
  // look 11 (two): "and 2 homes are for sale now", to read with the new group names
  function evLede(sold, listed, two) {
    const s = sold.filter(c => c.status === 'sold'), pr = s.map(c => +c.price).filter(x => x > 0), dates = s.map(c => c.sold_on).filter(Boolean).sort();
    const parts = [];
    if (pr.length) parts.push((pr.length === 1 ? 'One comparable home sold for ' + dollars(pr[0]) : pr.length + ' comparable homes sold between ' + dollars(Math.min(...pr)) + ' and ' + dollars(Math.max(...pr))) + (dates.length ? ' since ' + monthYear(dates[0]) : ''));
    if (listed.length) parts.push(two ? (listed.length === 1 ? 'one home is' : listed.length + ' homes are') + ' for sale now' : (listed.length === 1 ? 'one is' : listed.length + ' are') + ' on the market now');
    if (!parts.length) return '';
    const t = parts.join(', and '); return '<p class="apv-lede">' + esc(t.charAt(0).toUpperCase() + t.slice(1)) + '.</p>';
  }

  // the comparables rule (Tim, 25 November 2026): at least five nearby sales, ideally from the last three months, going back as far as
  // it takes to find three true comparables. Sold and "for context only" sales both count as nearby sales; only sold ones not for context
  // are true comparables. Sales in a never-mix group are never counted for a home outside it (or the other way round).
  // comps: every comparable (hidden ones are left out here); o: { today: 'YYYY-MM-DD', suburb, groups: [{ name, suburbs }] }
  // Returns { ok, items: [{ kind: ok|warn|err|info, text }] }, in plain words for Tim.
  // the line above the checker on Tim's screen
  const COMPS_RULE_LINE = 'At least five nearby sales of sold homes, ideally from the last three months, going back as far as it takes to find three true comparables that have sold. Homes for sale now are never counted: they show the vendor the competition.';
  function compsRule(comps, o) {
    o = o || {}; const today = o.today || new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
    const low = s => oneSuburb(s).toLowerCase();   // 095: a group's "St Clair" takes in a "Saint Clair" comparable
    // never-mix groups keep their sales apart; case-by-case groups (035) are counted, and only a mismatch the AI suggests is flagged
    const inG = (g, s) => (g.suburbs || []).some(x => low(x) === low(s)) && low(s);
    // one-suburb groups (039) are counted together, like any sale: neither never-mix nor checked case by case
    const groupOf = s => (o.groups || []).find(g => !['case_by_case', 'one_suburb'].includes(g.mode || 'never_mix') && inG(g, s));
    const cbcOf = s => (o.groups || []).find(g => g.mode === 'case_by_case' && inG(g, s));
    const back = new Date(today + 'T12:00:00'); back.setMonth(back.getMonth() - 3); const cut = back.toISOString().slice(0, 10);
    const items = [], add = (kind, text) => items.push({ kind, text });
    const shown = shownComps(comps), sg = groupOf(o.suburb);
    const mixed = c => { const g = groupOf(c.suburb); return (g || sg) && g !== sg; };
    shown.filter(c => mixed(c) && c.status !== 'context').forEach(c => { const g = groupOf(c.suburb) || sg;
      add('warn', c.address + ' is ' + (groupOf(c.suburb) ? 'in ' + c.suburb + ', in' : 'outside') + ' your never-mix group (' + g.name + '), so it isn\'t counted. Hide it, or mark it for context only.'); });
    const ok = shown.filter(c => !mixed(c));
    caseByCase(ok.filter(c => c.status !== 'listed' && cbcOf(c.suburb)), o.buyers, add, cbcOf);
    const near = ok.filter(c => c.status !== 'listed' && c.sold_on && c.ring !== 'further');
    const recentNear = near.filter(c => c.sold_on >= cut);
    const truth = ok.filter(c => c.status === 'sold' && c.sold_on).sort((a, b) => (a.sold_on < b.sold_on ? 1 : -1));
    const recentTrue = truth.filter(c => c.sold_on >= cut);
    // 065: the counts are of sold homes only (a home for sale now is never counted), and the words say so
    if (near.length >= 5) add('ok', near.length + ' nearby sales of sold homes: at least five are needed.');
    else add('err', (near.length ? 'Only ' + near.length + ' nearby sale' + (near.length === 1 ? '' : 's') + ' of sold homes' : 'No nearby sales of sold homes yet') + ': at least five are needed. Add ' + (5 - near.length) + ' more sold ' + (5 - near.length === 1 ? 'home' : 'homes') + ', from the same suburb first, then within 750 m, then 1.5 km.');
    if (near.length) { if (recentNear.length >= 5) add('ok', recentNear.length + ' of them sold in the last three months.');
      else add('info', recentNear.length + ' of them sold in the last three months, so older sales make up the rest. That is fine: go back as far as it takes.'); }
    if (recentTrue.length >= 3) add('ok', recentTrue.length + ' true comparables sold in the last three months: at least three sold homes are needed.');
    else if (truth.length >= 3) add('ok', '3 true comparables sold, going back to ' + monthYear(truth[2].sold_on) + '.');
    else add('err', (truth.length ? 'Only ' + truth.length + ' true comparable' + (truth.length === 1 ? '' : 's') + ' sold' : 'No true comparables sold yet') + ': three sold homes are needed. Go further back in time until you find ' + (3 - truth.length === 1 ? 'one more' : (3 - truth.length) + ' more') + '.');
    if (!shown.some(c => c.status === 'listed')) add('info', 'No home for sale now is shown. Add any homes for sale that compete with this one: buyers will compare them. They are never counted as sales.');
    shown.filter(c => c.status !== 'listed' && !c.sold_on).forEach(c => add('warn', 'Add the sale date for ' + c.address + '.'));
    shown.filter(needsPrice).forEach(c => add('warn', 'Add the advertised price for ' + c.address + ', or choose a marketing method without one. Until then its card shows no price line.'));
    shown.filter(c => !c.ring).forEach(c => add('warn', 'Set how near ' + c.address + ' is: same suburb, within 750 m, within 1.5 km, or further.'));
    shown.filter(c => !cmpShown(c)).forEach(c => add('warn', 'How ' + c.address + ' compares ' + (String(c.compare_text || '').trim() ? 'isn\'t ticked yet' : 'isn\'t written yet') + ', so the vendor won\'t see a comparison.'));
    shown.filter(c => String(c.ad_text || '').trim() && !adHidden(c) && !adShown(c)).forEach(c => add('warn', 'The advertisement wording for ' + c.address + ' isn\'t shown to the vendor: ' + wordingProblem(c.ad_text).replace(/\.$/, '') + '.'));
    return { ok: !items.some(x => x.kind === 'err'), items };
  }
  // case-by-case suburbs (Tim, 27 November 2026): the AI's verdict on each sale there and on the subject (b: the latest check,
  // { subject: { verdict, reason }, comps: { id: { verdict, reason } } }). Only a mismatch is flagged, as a suggestion; "unclear" or no
  // check flags nothing, with a plain note. The verdicts and reasons are Tim's alone: this list is only ever on his screen.
  function caseByCase(list, b, add, cbcOf) {
    if (!list.length) return;
    const names = Array.from(new Set(list.map(c => cbcOf(c.suburb).name))).join(', ');
    const has = c => !!(b && b.comps && b.comps[c.id]), unchecked = list.filter(c => !has(c)), sv = b && b.subject ? b.subject.verdict : '';
    if (unchecked.length) add('info', (unchecked.length === 1 ? unchecked[0].address + ' is' : unchecked.length + ' sales are') + ' in a suburb you check case by case (' + names + '). Use "Check who they appeal to" and the AI will look at ' + (unchecked.length === 1 ? 'it' : 'each one') + '.');
    const done = list.filter(has); if (!done.length) return;
    if (!['owner', 'investor'].includes(sv)) { add('info', 'The AI couldn\'t tell who this home would appeal to, so no case-by-case sale is flagged. Check ' + (done.length === 1 ? 'it' : 'them') + ' yourself.'); return; }
    done.forEach(c => { const v = b.comps[c.id], why = String(v.reason || '').trim().replace(/[.\s]+$/, '');
      if (!['owner', 'investor'].includes(v.verdict)) add('info', c.address + ': no clear read on who it appealed to, so it isn\'t flagged. Check it yourself.');
      else if (v.verdict !== sv) add('warn', c.address + (v.verdict === 'investor' ? ' looks like an investor or student sale' : ' looks like a family or owner-occupier sale') + (why ? ' (' + why + ')' : '') + ', and this home looks like ' + (sv === 'owner' ? 'an owner-occupier home' : 'it would appeal to investors') + '. A suggestion only: keep it, hide it, or mark it for context only.'); });
  }
  // a report Tim uploaded (035): the packs for the existing import, from only the items he ticked. res: the reading ({ report, comps,
  // market }); comps, months: the ticked ids; now: an ISO time for when no report date is printed. The source is the report's own.
  const PACK_KEYS = ['ref', 'status', 'address', 'suburb', 'price', 'sold_on', 'listed_on', 'method', 'days_to_sell', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv', 'agency', 'distance_m'];
  function reportPacks(res, comps, months, now) {
    const rep = (res && res.report) || {}, source = ['relab', 'reinz'].includes(rep.source) ? rep.source : 'other';
    const at = /^\d{4}-\d{2}-\d{2}$/.test(rep.date || '') ? rep.date + 'T12:00:00+13:00' : now;
    const cp = ((res && res.comps) || []).filter(c => (comps || []).includes(c.id)).map(c => { const x = {}; PACK_KEYS.forEach(k => { if (c[k] != null && c[k] !== '') x[k] = c[k]; }); x.source = source; return x; });
    const mp = ((res && res.market) || []).filter(m => (months || []).includes(m.id)).map(m => { const x = {}; ['area', 'month', 'median', 'lower_quartile', 'upper_quartile', 'sales', 'days_to_sell'].forEach(k => { if (m[k] != null && m[k] !== '') x[k] = m[k]; }); return x; });
    return { comps: cp.length ? { format: 'mre.comps/1', source, gathered_at: at, comps: cp } : null, market: mp.length ? { format: 'mre.market/1', gathered_at: at, months: mp } : null };
  }
  // what the reader found, in one line, for Tim's review list
  function reportLine(c) {
    return [c.suburb, c.status === 'listed' ? (c.price ? 'asking ' + dollars(c.price) : 'on the market') : (c.price ? dollars(c.price) : ''), c.status === 'listed' ? (c.listed_on ? 'listed ' + longDate(c.listed_on) : '') : (c.sold_on ? 'sold ' + longDate(c.sold_on) : ''),
      c.method, c.bedrooms != null ? c.bedrooms + ' bed' : '', c.bathrooms != null ? num1(c.bathrooms) + ' bath' : '', c.living_areas != null ? c.living_areas + ' living' : '', c.floor_m2 ? num1(c.floor_m2) + ' m² floor' : '', c.land_m2 ? num1(c.land_m2) + ' m² land' : '',
      c.cv ? 'CV ' + dollars(c.cv) : '', c.agency, c.distance_m != null ? km(c.distance_m) + ' away' : '', c.ref ? 'ref ' + c.ref : ''].filter(x => String(x || '').trim()).join(', ');
  }
  const monthYear = d => { const x = /^(\d{4})-(\d{2})/.exec(String(d || '')); return x ? ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][+x[2] - 1] + ' ' + x[1] : ''; };

  // a photo dropped from Tim's download folder: which comparable it belongs to. By its file name in the pack's photo list, else by a
  // name that starts with the comparable's reference (RB-R1_1.jpg for reference RB-R1). Returns the comparable's id, or ''.
  function matchPhoto(fileName, comps) {
    const base = String(fileName || '').split(/[\\/]/).pop().trim().toLowerCase(); if (!base) return '';
    const byHint = (comps || []).find(c => (c.photo_hints || []).some(h => h && String(h.file || '').toLowerCase() === base)); if (byHint) return byHint.id;
    const byRef = (comps || []).filter(c => c.source_ref).sort((a, b) => String(b.source_ref).length - String(a.source_ref).length)
      .find(c => { const r = String(c.source_ref).toLowerCase(); return base.startsWith(r) && /^[_\-. ]/.test(base.slice(r.length)); });
    return byRef ? byRef.id : '';
  }

  // near-duplicate addresses: the same rules as appraisal_addr_parts() and appraisal_addr_same() in migration 034, case for case
  const CANON = { street: 'st', str: 'st', saint: 'st', road: 'rd', avenue: 'ave', av: 'ave', crescent: 'cres', cr: 'cres', place: 'pl', terrace: 'tce', ter: 'tce', drive: 'dr', lane: 'ln', highway: 'hwy', court: 'ct', crt: 'ct', grove: 'gr', parade: 'pde', square: 'sq', close: 'cl', esplanade: 'esp', boulevard: 'blvd', mount: 'mt', heights: 'hts', track: 'trk' };
  const TYPES = ['st', 'rd', 'ave', 'cres', 'pl', 'tce', 'dr', 'ln', 'hwy', 'ct', 'gr', 'pde', 'sq', 'cl', 'esp', 'blvd', 'way', 'rise', 'hts', 'trk', 'mews', 'row', 'view', 'walk', 'quay', 'loop', 'glade', 'glen'];
  const DIRS = ['north', 'south', 'east', 'west', 'upper', 'lower', 'extension', 'ext', 'n', 's', 'e', 'w'];
  function addrParts(p) {
    const segs = []; let pc = '';
    String(p == null ? '' : p).toLowerCase().replace(/[āēīōū]/g, ch => ({ ā: 'a', ē: 'e', ī: 'i', ō: 'o', ū: 'u' }[ch])).split(',').forEach(seg => {
      const t = seg.replace(/[^a-z0-9/-]+/g, ' ').trim(); if (!t) return;
      let toks = t.split(' ');
      for (;;) { const n = toks.length; if (!n) break; const z = toks[n - 1];
        if (/^[0-9]{4}$/.test(z) && (n > 1 || segs.length > 0)) { pc = z; toks = toks.slice(0, n - 1); }
        else if (['nz', 'otago', 'aotearoa'].includes(z)) toks = toks.slice(0, n - 1);
        else if (n > 1 && z === 'zealand' && toks[n - 2] === 'new') toks = toks.slice(0, n - 2);
        else if (n > 1 && z === 'city' && toks[n - 2] === 'dunedin') toks = toks.slice(0, n - 2);
        else if (z === 'dunedin' && !(n > 1 && ['north', 'south', 'east', 'west', 'central'].includes(toks[n - 2]))) toks = toks.slice(0, n - 1);
        else break; }
      if (!toks.length) return;
      segs.push(toks.map(x => CANON[x] || x).join(' '));
    });
    if (!segs.length) return { num: '', street: '', suburb: '', known: false, toks: '', pc };
    let rest = segs, first = rest[0].split(' '), num = '';
    const UNIT = /^[0-9]+[a-z]?$/;
    if (['flat', 'unit', 'apartment', 'apt'].includes(first[0]) && UNIT.test(first[1] || '')) {
      if (UNIT.test(first[2] || '')) first = [first[1] + '/' + first[2]].concat(first.slice(3));
      else if (first.length === 2 && rest.length >= 2 && UNIT.test(rest[1].split(' ')[0])) { const nx = rest[1].split(' '); first = [first[1] + '/' + nx[0]].concat(nx.slice(1)); rest = rest.slice(1); }
    }
    if (first[0] === 'lot' && UNIT.test(first[1] || '')) { num = 'lot' + first[1]; first = first.slice(2); }
    else if (/^[0-9]+[a-z]?([/-][0-9]+[a-z]?)?$/.test(first[0])) {
      num = first[0]; first = first.slice(1);
      if (/^[0-9]+$/.test(num) && /^[a-z]$/.test(first[0] || '') && first.length >= 3) { num += first[0]; first = first.slice(1); }
    }
    if (num && !first.length && rest.length >= 2) { first = rest[1].split(' '); rest = rest.slice(1); }
    const street = first.join(' '), known = rest.length >= 2 && street !== '', suburb = known ? rest[1] : '';
    return { num, street, suburb, known, toks: (street + ' ' + suburb).trim(), pc };
  }
  // 'same', 'maybe' (offer it, never a block) or '': appraisal_addr_match() in migration 034, case for case
  function addrMatch(a, b) {
    const x = addrParts(a), y = addrParts(b);
    if (!x.num || x.num !== y.num || !x.street || !y.street) return '';
    if (x.pc && y.pc && x.pc !== y.pc) return '';
    if (x.known && y.known) return x.street === y.street && x.suburb === y.suburb ? 'same' : '';
    if (x.known || y.known) { const [k, s] = x.known ? [x, y] : [y, x]; return s.toks === k.toks ? 'same' : s.toks === k.street ? 'maybe' : ''; }
    if (x.toks === y.toks) return 'same';
    const [st, lt] = x.toks.length <= y.toks.length ? [x.toks, y.toks] : [y.toks, x.toks];
    if (lt.slice(0, st.length + 1) !== st + ' ') return '';
    const w = st.split(' '), next = lt.slice(st.length + 1).split(' ')[0];
    return TYPES.includes(w[w.length - 1]) && !DIRS.includes(next) ? 'maybe' : '';
  }
  const addrSame = (a, b) => addrMatch(a, b) === 'same';

  // the method names for the editor: the first cell of each row of the ways-to-sell table, up to its first comma
  function methodNames(rec) {
    const s = ((rec && rec.sections) || []).find(x => x && x.type === 'methods');
    return s ? (s.rows || []).map(r => String(r[0] || '').split(',')[0].trim()).filter(Boolean) : [];
  }
  // checks the fields Tim typed; returns a problem in plain words, or ''
  function checkFields(f) {
    for (const r of (f.ranges || [])) {
      if (!(r.low > 0 && r.high > 0)) return 'Each range needs a low and a high figure.';
      if (r.low >= r.high) return 'The low figure must be below the high figure (' + (r.option || r.key) + ').';
    }
    if (!String(f.bedrooms || '').trim()) return 'Bedrooms can\'t be empty.';
    return wordingProblem(f.bedrooms) || wordingProblem((f.method || {}).name) || wordingProblem((f.method || {}).text);
  }
  // a sealed copy's look: 4 from 045 (the price scatter), 3 from 044, 2 from 043 (the headings about the seller), else 1 (drawn as it was sealed)
  const sealedLook = c => { const n = Math.floor(+((c || {}).look)); return n >= 1 && n <= LOOK ? n : 1; };
  window.APPR = { openPage, planPick, planFor, planBook, plansAt, planSave, planMoved, WAYS_TO_PAY, LIST_NOW_URL, PAGE_NAMES, PRICE_PAGE, sealedLook, LOOK, OLD_HEADINGS, clipPlay, cherries, CHERRY, rangeAlt, withDefaultHeader, defaultHeader, CLIP_ID, render, brand, pyramid, PRICE_WORDING, reachText, pvOf, videoUrl, contactFor, reachVerb, subjectOf, diffTags, CMP_ROWS, TENURES, TENURE_WORDS, tenureName, tenureUp, tenureStale, tenureNote, suburbSales, pastYear, joinedSuburbs, suburbName, areaName, SUB_SCREEN, videoEmbed, embedSrc, aboutTabs, YOURS_KEYS, heroPreview: (sec, ev) => hero(sec, ev, '', true), MOCK_LINE, navLabel, fmtRange, dollars, inline, methodNames, checkFields, wordingProblem,
    oneSuburb, vendorComp, VENDOR_COMP, EDGE_TAGS, edgeTag, edgeStep, NEVER_NAMED, NEVER_HELD, neverHeld, HELD_OUT, heldKind, STATUS_WORDS, FOR_SALE, SALES_HEADING, SALES_LEDE, FOR_SALE_LEDE, grouped, LIST_METHODS, noPrice, needsPrice, forSaleLine, daysOnMarket, forSaleWhen, COMPS_RULE_LINE, RINGS, ringWords, compsRule, reportPacks, reportLine, matchPhoto, addrParts, addrSame, addrMatch, carousel, adShown, cmpShown, evidence, evidenceFull, adHidden, adFlag,
    METHODS, WAYS, WAYS_HEADING, OPEN, wayOf, wayFigure, CAMPAIGNS, MAX_WEEKS, campaignOf, waveFor, stepsFor, methodSentence, remethod, reword, REWORDED, PRICE_HEADING, PREP_HEADING, PREP_LEDE, PREP_TIE, PREP_TAGS, PREP_MAX, PAIR_NAMES, prepItems, isHill, suburbOf, plansFor, checkSetup, reachOffProblem, REACH_OFF, writeStandard, sectionsProblem,
    CLOSER, CLOSER_BLURB_OLD, CLOSER_BLURB_10, CLOSER_BLURB_17, FEE_BUTTON, FEE_BUTTON_19, CLOSER_BUTTON_OLD, CLOSER_LEN, closerOf, FEE_WHERE, feeWords, closerProblem, closerSection, FEE_KEYS, FIGURE_PROBLEM, figureProblem, wordingOf,
    DOCS_HEADING, DOCS_LEDE, DOC_STD, DOC_STD_ORDER, DOCS_MAX, DOC_TITLE_MAX, DOCS_LOCKED_NOTE, docsDefault, docsItems, docsOf, docsProblem, docLinkId, openedAt, contactProblem, planPreview: c => planBuyers(Object.assign({ stage: STAGES.buyers, people: [] }, c)),
    DEFAULT_NOTE, BASIC_NOTE, INSPECTED, isBasic, isShort, EXTRAS, EXTRA_KEYS, extraName, extraStep, extrasOf, hasExtra, extraNeeds, extraEmpty, usualExtras, putExtras, extrasFrom, shortPages, shortSetup, SELL_HEADING, BUYERS_HEADING, DALMORE_LINE, HEAD_AND_SHOULDERS, VALUATION_LABEL,
    TPL_ORDER, TPL_BLOCKS, TPL_OFFABLE, TPL_KEYS, DEFAULT_WORDS, WORD_LEN, wordsOf, orderOf, offOf, hillLine, templateClean, templateDefaults, TEMPLATE_SEEDS, suggestTemplate, applyTemplate, switchSummary, switchKeeps, setupFromTemplate, checkTemplate,
    shownComps, compsInOrder, isShown, phaseB, checkSections, adRefusals, adCta, sendAdProblem, homeFacts, CLIP, clipSpeed, clipLen, HOME_FACTS, HOME_FACT_KEYS, MOCKUP_LABEL, LIBRARY_CREDIT, STAGES, reviewsShown, httpsUrl, VIDEO_URL };
})();
