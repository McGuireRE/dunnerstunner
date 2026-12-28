// The headings are about the seller and the recommendation, not about Tim (Tim, 30 November 2026), in Node with invented data only:
// "How I would sell it" is now "Recommended marketing method" (written so, and an appraisal written before is drawn so, on the live page
// and in a sealed copy alike, since both use this one drawing); "The buyers I have in mind" is now "Which buyers would be attracted to
// your property"; the price dots' key says "The range" ("The ranges"), not "My range, shaded". Kept as Tim's: "What I heard from you",
// his letter, his video, and the statement that the price is his opinion, not a registered valuation. The drafting prompts for the
// blurbs ask for no "I", "me" or "my".
const fs = require('fs'), path = require('path'), vm = require('vm');
const errs = [], out = {};
const expect = (c, m) => { if (!c) errs.push(m); };
(async () => {
  const win = {}; const ctx = vm.createContext({ window: win, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set });
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'market-core.js'), 'utf8'), ctx);
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'appraisal-core.js'), 'utf8'), ctx);
  const APPR = win.APPR, MKT = win.MKT;
  const cat = { PACKAGES: { digital: { name: 'Digital', price: 1500, tagline: 'Online first.', items: { TM: 1 } } }, ITEMS: {}, CATALOGUE: [{ items: [{ name: 'Professional photos' }] }] };
  const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'deadline', plan: 'digital', basis: 'comparables', header: 'claude',
    buyers: { ticked: true, text: 'RB buyers who love a garden.', tags: ['Gardeners'] } };
  const w = APPR.writeStandard(SETUP, [{ key: 'A', option: 'Your home', low: 510000, high: 560000 }], { address: 'RB 3 Heading Road, Rbvale', preparedOn: '2026-11-30', cat });
  const heads = w.sections.filter(s => s.type === 'heading').map(s => s.text);
  expect(heads.includes('Recommended marketing method') && !heads.includes('How I would sell it'), 'written: "Recommended marketing method": ' + heads.join('|'));
  const h2 = h => [...h.matchAll(/<h2[^>]*>([\s\S]*?)<\/h2>/g)].map(m => m[1].replace(/<[^>]+>/g, ''));
  const chips = h => [...h.matchAll(/data-apv-go="[^"]*"[^>]*>([^<]*)<\/a>/g)].map(m => m[1]);
  const rec = { address: 'RB 3 Heading Road, Rbvale', prepared_on: '2026-11-30', setup: { v: 1 }, fields: w.fields, sections: w.sections };
  const now = APPR.render(rec, {});
  out.now = h2(now); out.nowChips = chips(now);
  expect(out.now.includes('Recommended marketing method') && out.now.includes('Which buyers would be attracted to your property') && !/How I would sell it|The buyers I have in mind/.test(now), 'drawn: the new headings: ' + out.now.join('|'));
  expect(out.nowChips.includes('Campaign') && out.nowChips.includes('Your buyers'), 'their jump chips keep their short names: ' + out.nowChips.join('|'));
  // an appraisal written before (its sections say "How I would sell it") is drawn with the new words, the rest as it was
  const old = Object.assign({}, rec, { sections: w.sections.map(s => s.type === 'heading' && s.text === 'Recommended marketing method' ? { type: 'heading', text: 'How I would sell it' } : s) });
  const oldH = APPR.render(old, {});
  expect(oldH === now, 'an appraisal written before is drawn exactly as one written now');
  // a heading Tim typed himself that merely contains the words is left alone
  const own = APPR.render(Object.assign({}, rec, { sections: [{ type: 'heading', text: 'How I would sell it, step by step' }, { type: 'para', text: 'RB words.' }] }), {});
  expect(h2(own).includes('How I would sell it, step by step'), 'Tim\'s own heading is never rewritten');
  // a hand-loaded appraisal (no set-up) is Tim's own wording: drawn as he wrote it
  const hand = APPR.render({ title: 'RB hand', sections: [{ type: 'heading', text: 'How I would sell it' }, { type: 'para', text: 'RB words.' }] }, null);
  expect(h2(hand).includes('How I would sell it'), 'a hand-loaded appraisal keeps its own heading');
  // kept as Tim's own
  expect(/What I heard from you/.test(APPR.render(Object.assign({}, rec, { sections: [{ type: 'heard', stage: 1, items: ['RB you want a quick sale.'] }] }), {})), '"What I heard from you" kept');
  expect(/not a registered valuation: my opinion/.test(now) && APPR.VALUATION_LABEL === 'This is an appraisal, not a registered valuation: my opinion of the range buyers are likely to pay, from recent sales and the market today.', 'the price is Tim\'s opinion, not a registered valuation: kept');
  // the price dots' key
  const pts = [{ n: 1, price: 520000, status: 'sold', label: 'RB 1' }, { n: 2, price: 540000, status: 'sold', label: 'RB 2' }];
  const one = MKT.dots(pts, [{ key: 'A', low: 510000, high: 560000 }]), two = MKT.dots(pts, [{ key: 'A', option: 'A', low: 510000, high: 530000 }, { key: 'B', option: 'B', low: 530000, high: 560000 }]);
  expect(/<\/i>The range<\/span>/.test(one) && /with the range shaded/.test(one) && /<\/i>The ranges<\/span>/.test(two) && /with the ranges shaded/.test(two) && !/range, shaded|My ranges?, shaded|with my range/.test(one + two), 'the key: "The range", "The ranges"');
  // the drafting prompts: blurbs about them, not Tim
  const S = await import(path.join(__dirname, '..', '..', 'fn', 'prefill_shared.ts'));
  expect(S.DRAFT_SYSTEM.compare.endsWith(S.ABOUT_THEM) && S.DRAFT_SYSTEM.buyers.endsWith(S.ABOUT_THEM) && /never use "I", "me", "my" or "mine"/.test(S.ABOUT_THEM), 'compare and buyers drafts: no "I", "me" or "my"');
  expect(!/From what you've told me/.test(S.DRAFT_SYSTEM.buyers) && /with no "I", "me" or "my" in it/.test(S.DRAFT_SYSTEM.ad), 'no "told me" example; the ad title has no "I" or "my"');
  expect(!/—|–/.test(S.ABOUT_THEM + APPR.SELL_HEADING + APPR.BUYERS_HEADING), 'no em or en dashes');
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
