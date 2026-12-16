// For-sale homes on an appraisal (065, look 11, Tim, December 2026), run in Node with no browser and invented data only.
// Covers: (1) a copy sealed at look 10 or below draws EXACTLY as it did before this change, byte for byte, against the frozen copies of
// the drawing at 1aa5ae3 (tests/files/appraisal-core-1aa5ae3.js and market-core-1aa5ae3.js), for every look from 1 to 10 and a mix of
// sold, for-sale, for-context and hidden homes in any order; (2) look 11: "Recent sales" then "For sale now", numbered straight through
// on the cards, the dots and squares, the "See the figures" table and "Comparable N" in the suburb's sales, whatever Tim's order; no
// group with no home; no filter buttons; (3) the for-sale card's large line for each kind of method, and "Price on request"; (4) days on
// the market: worked out from the listing date to the appraisal's date, typed over by Tim, never negative, left out when unknown, and in
// a sealed copy exactly as sealed (never worked out again); (5) a home for sale by deadline, auction, tender or negotiation has no square;
// (6) the line under "The price evidence at a glance" and the chart's words; (7) the checker's wording.
const fs = require('fs'), path = require('path'), vm = require('vm');
const errs = [], out = {};
const expect = (c, m) => { if (!c) errs.push(m); };
const SRC = path.join(__dirname, '..', 'src'), FILES = path.join(__dirname, 'files');
function load(market, core) {
  const win = {}; const ctx = vm.createContext({ window: win, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set });
  vm.runInContext(fs.readFileSync(market, 'utf8'), ctx);
  vm.runInContext(fs.readFileSync(core, 'utf8'), ctx);
  return win.APPR;
}
const NEW = load(path.join(SRC, 'market-core.js'), path.join(SRC, 'appraisal-core.js'));
const OLD = load(path.join(FILES, 'market-core-1aa5ae3.js'), path.join(FILES, 'appraisal-core-1aa5ae3.js'));
const cat = { PACKAGES: { digital: { name: 'Digital', price: 1500, tagline: 'Online first.', items: { TM: 1 } } }, ITEMS: {}, CATALOGUE: [{ items: [{ name: 'Professional photos' }] }] };
const ranges = [{ key: 'A', option: 'Your home', low: 640000, high: 700000 }];
const SETUP = { v: 1, suburb: 'Rbvale', note: 'Thanks for having me.', preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'deadline', plan: 'digital', market: true };
const w = NEW.writeStandard(SETUP, ranges, { address: '8 Placeholder Place, Rbvale', preparedOn: '2026-12-16', cat });
const recOf = (look, extra) => Object.assign({ title: w.title, address: '8 Placeholder Place, Rbvale', prepared_on: '2026-12-16', setup: SETUP, fields: w.fields, sections: w.sections }, look ? { look } : {}, extra || {});
// Tim's order mixes them: a for-sale home first, a sold one, a hidden for-sale one, context, another for-sale one, sold
const C = [
  { id: 'L1', position: 1, status: 'listed', address: '8 Placeholder Place, Rbvale', suburb: 'Rbvale', price: 695000, method: 'Enquiries over', listed_on: '2026-11-20', ring: '750m', bedrooms: 3, bathrooms: 2, floor_m2: 126, land_m2: 455, compare_text: 'Much the same as yours.', compare_ticked: true },
  { id: 'S1', position: 2, status: 'sold', address: '12 Sample Street, Rbvale', suburb: 'Rbvale', price: 742000, sold_on: '2026-10-28', method: 'Deadline sale', days_to_sell: 19, ring: 'suburb', bedrooms: 3, agency: 'RB Realty' },
  { id: 'H1', position: 3, shown: false, status: 'listed', address: '1 Hidden Lane, Rbvale', price: 600000, listed_on: '2026-12-01', ring: 'suburb' },
  { id: 'X1', position: 4, status: 'context', address: '3 Context Crescent, Rbvale', suburb: 'Rbvale', price: 610000, sold_on: '2026-09-02', ring: 'further' },
  { id: 'L2', position: 5, status: 'listed', address: '5 Example Terrace, Rbvale', suburb: 'Rbvale', price: 730000, method: 'Auction', listed_on: '2026-12-10', ring: 'suburb', agency: 'RB Agents' },
  { id: 'S2', position: 6, status: 'sold', address: '20 Model Road, Rbvale', suburb: 'Rbvale', price: 655000, sold_on: '2026-11-15', ring: '1500m' }];
const subSales = { suburb: 'Rbvale', suburbs: ['Rbvale'], area: 'Rbvale', from: '2025-12-16', to: '2026-12-16', rows: [
  { sold_on: '2026-10-28', address: '12 Sample Street, Rbvale', price: 742000, bedrooms: 3 }, { sold_on: '2026-11-15', address: '20 Model Road, Rbvale', price: 655000 }, { sold_on: '2026-08-01', address: '99 Other Road, Rbvale', price: 500000 }] };
const months = Array.from({ length: 12 }, (_, i) => ({ area: 'Dunedin', month: `2026-${String(i + 1).padStart(2, '0')}-01`, median: 600000 + i * 1000, sales: 100, days_to_sell: 30, source: 'reinz', gathered_at: '2026-12-05T09:00:00+13:00' }));
const evOf = (comps, o) => Object.assign({ comps, photos: { S1: [{ url: 'https://img.example.test/s1.jpg' }], L1: [{ url: 'https://img.example.test/l1.jpg' }, { url: 'https://img.example.test/l1b.jpg' }] }, months, market: true, subject: { bedrooms: 3, bathrooms: 1, floor_m2: 118, land_m2: 612 }, suburbSales: subSales }, o || {});

// ── 1. a copy sealed at look 1 to 10 draws exactly as before ──
const variants = {
  mixed: C, soldOnly: C.filter(c => c.status !== 'listed'), listedOnly: C.filter(c => c.status === 'listed'),
  noPrice: C.map(c => c.status === 'listed' ? Object.assign({}, c, { price: null, method: '' }) : c),
  // 065's new keys on a comparable (a live row read with them, or a sealed copy at look 11) never change an older look's drawing
  newKeys: C.map(c => c.status === 'listed' ? Object.assign({}, c, { days_on_market: 9, days_at: '2026-12-16' }) : c),
  noDate: C.map(c => c.status === 'listed' ? Object.assign({}, c, { listed_on: null }) : c) };
out.same = {};
for (let look = 1; look <= 10; look++) for (const [k, list] of Object.entries(variants)) for (const ph of [true, false]) {
  const ev = evOf(list, ph ? {} : { photos: {} });
  const a = OLD.render(recOf(look), ev), b = NEW.render(recOf(look), ev);
  if (a !== b) { out.same[look + ':' + k + ':' + ph] = false; let i = 0; while (a[i] === b[i]) i++; errs.push('look ' + look + ' (' + k + (ph ? ', photos' : '') + ') draws differently from before at: ' + JSON.stringify(a.slice(i - 80, i + 80)) + ' / ' + JSON.stringify(b.slice(i - 80, i + 80))); }
  else out.same[look + ':' + k + ':' + ph] = true;
}
expect(Object.keys(out.same).length === 120 && Object.values(out.same).every(Boolean), 'every look from 1 to 10 draws byte for byte as at 1aa5ae3');
// the chart alone, with no words given, is exactly as before too
const P = [{ n: 1, price: 700000, status: 'listed', label: 'A', when: 'listed 1 December 2026', date: '2026-12-01' }, { n: 2, price: 650000, status: 'sold', label: 'B', when: '2 November 2026', date: '2026-11-02' }];
const mOld = (() => { const win = {}; const ctx = vm.createContext({ window: win, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set }); vm.runInContext(fs.readFileSync(path.join(FILES, 'market-core-1aa5ae3.js'), 'utf8'), ctx); return win.MKT; })();
const mNew = (() => { const win = {}; const ctx = vm.createContext({ window: win, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set }); vm.runInContext(fs.readFileSync(path.join(SRC, 'market-core.js'), 'utf8'), ctx); return win.MKT; })();
expect(mOld.scatter(P, ranges) === mNew.scatter(P, ranges), 'the scatter with no words given draws exactly as before');
const sNew = mNew.scatter(P, ranges, { listed: 'For sale now' });
expect(/For sale now/.test(sNew) && !/On the market/.test(sNew) && /homes for sale now are squares/.test(sNew), 'look 11: the chart says "For sale now" in its key, table and description');

// ── 2. look 11: two groups, numbered straight through ──
const live = NEW.render(recOf(0), evOf(C));
const h2 = [...live.matchAll(/<h2 id="[^"]+">([\s\S]*?)<\/h2>/g)].map(m => m[1]);
out.h2 = h2;
expect(h2.indexOf('Recent sales') >= 0 && h2.indexOf('For sale now') === h2.indexOf('Recent sales') + 1 && h2.indexOf('The price evidence at a glance') === h2.indexOf('Recent sales') - 1 && !h2.includes('Sales and current listings'), 'look 11: "Recent sales" then "For sale now", after the price evidence: ' + h2.join('|'));
expect(!/data-apv-f=/.test(live) && !/apv-filters/.test(live), 'look 11: no All / Sold / On the market buttons');
expect(live.includes('<p class="apv-lede">Homes a buyer could choose in place of yours today. They show how each is being marketed, not what it will sell for.</p>'), 'the lede under "For sale now"');
const cards = [...live.matchAll(/<article class="apv-comp[^"]*" data-comp="([^"]+)" data-n="(\d+)"/g)].map(m => m[1] + '=' + m[2]);
out.cards = cards;
expect(cards.join() === 'S1=1,X1=2,S2=3,L1=4,L2=5', 'cards: sold and context in Tim\'s order, then for sale in his order, numbered 1 to 5, the hidden one left out: ' + cards);
const groupOf = g => { const m = new RegExp('<div class="apv-comps" data-group="' + g + '">([\\s\\S]*?)</div></article></div>').exec(live); return m ? [...m[1].matchAll(/data-comp="([^"]+)"/g)].map(x => x[1]) : []; };
expect(groupOf('sold').join() === 'S1,X1,S2' && /data-group="listed">[\s\S]*data-comp="L1"[\s\S]*data-comp="L2"/.test(live), 'each card sits in its group');
const dotN = [...live.matchAll(/<g class="mk-dot (\w+)" data-n="(\d+)"/g)].map(m => m[2] + m[1]);
out.dots = Array.from(new Set(dotN));
expect(out.dots.includes('1sold') && out.dots.includes('2context') && out.dots.includes('3sold') && out.dots.includes('4listed') && !out.dots.some(x => /^5/.test(x)), 'the dots and squares carry the cards\' numbers, and the auction home has no square: ' + out.dots);
const fig = /<table[^>]*>[\s\S]*?<\/table>/.exec(live.slice(live.indexOf('mk-scatter')))[0];
const figRows = [...fig.matchAll(/<tr><td[^>]*>(\d+)<\/td><td[^>]*>([^<]*)<\/td>/g)].map(m => m[1] + ':' + m[2]);
out.figRows = figRows;
expect(figRows.join('|') === '1:12 Sample Street, Rbvale|2:3 Context Crescent, Rbvale|3:20 Model Road, Rbvale|4:8 Placeholder Place, Rbvale', '"See the figures" uses the same numbers: ' + figRows.join('|'));
expect(/For sale now<\/td>/.test(fig) && !/On the market/.test(fig), 'the figures table says "For sale now"');
const subN = [...live.matchAll(/data-comp-n="(\d+)"[\s\S]*?Comparable (\d+)<\/span> ([^<]+)</g)].map(m => m[1] + '/' + m[2] + ':' + m[3]);
out.subN = subN;
expect(subN.join('|') === '3/3:20 Model Road, Rbvale|1/1:12 Sample Street, Rbvale', '"Comparable N" in the suburb\'s sales uses the same numbers: ' + subN.join('|'));
expect(/<p class="apv-lede">2 comparable homes sold between \$655,000 and \$742,000 since October 2026, and 2 homes are for sale now\.<\/p>/.test(live), 'the line under the price evidence reads with the new names: ' + (/<h2 id="[^"]+">The price evidence at a glance<\/h2>(<p class="apv-lede">[^<]*<\/p>)/.exec(live) || [])[1]);
expect(!/on the market now/.test(live), 'no "on the market now" in look 11');
// no for-sale home: no "For sale now" group; no sold home: no "Recent sales" group
const soldOnly = NEW.render(recOf(0), evOf(variants.soldOnly)), listedOnly = NEW.render(recOf(0), evOf(variants.listedOnly));
expect(/>Recent sales</.test(soldOnly) && !/>For sale now<\/h2>/.test(soldOnly), 'no home for sale: no "For sale now" group');
expect(!/>Recent sales</.test(listedOnly) && />For sale now<\/h2>/.test(listedOnly) && /<p class="apv-lede">2 homes are for sale now\.<\/p>/.test(listedOnly), 'no sold home: no "Recent sales" group, and the line counts the homes for sale');
expect((listedOnly.match(/Swipe through each home's photos/g) || []).length === 1 && (live.match(/Swipe through each home's photos/g) || []).length === 1, 'the photo line once, under the first group');

// ── 3. the for-sale card's lines ──
const card = (html, id) => { const i = html.indexOf('data-comp="' + id + '"'); return html.slice(i, html.indexOf('</article>', i)); };
const big = h => (/<p class="apv-comp-price">([^<]*)<\/p>/.exec(h) || [])[1] || '';
const howL = h => (/<p class="apv-comp-how">([^<]*)<\/p>/.exec(h) || [])[1] || '';
const L1 = card(live, 'L1'), L2 = card(live, 'L2'), S1 = card(live, 'S1');
expect(/<span class="apv-tag st-listed">For sale now<\/span>/.test(L1) && !/On the market/.test(L1), 'the for-sale card\'s tag is "For sale now"');
expect(big(L1) === 'Enquiries over $695,000' && howL(L1) === 'Listed 20 November 2026, 26 days on the market at 16 December 2026', 'Enquiries over: the method and price, then the listed line: ' + big(L1) + ' / ' + howL(L1));
expect(big(L2) === 'Auction' && howL(L2) === 'Listed 10 December 2026, 6 days on the market at 16 December 2026, RB Agents', 'Auction: the method alone (no price even though one is stored): ' + big(L2) + ' / ' + howL(L2));
expect(big(S1) === '$742,000' && howL(S1) === 'Sold 28 October 2026, Deadline sale, sold in 19 days, RB Realty' && /<span class="apv-tag st-sold">Sold<\/span>/.test(S1), 'a sold card is as before');
const one = (c, rec) => card(NEW.render(rec || recOf(0), evOf([Object.assign({ id: 'Z', status: 'listed', address: '8 Placeholder Place, Rbvale', ring: 'suburb' }, c)])), 'Z');
const lines = {
  asking: one({ method: 'Asking price', price: 720000, listed_on: '2026-12-15' }), offers: one({ method: 'Offers over', price: 650000 }), own: one({ method: 'Buyer enquiry over', price: 640000 }),
  deadline: one({ method: 'Deadline sale', price: 700000 }), tender: one({ method: 'Tender' }), nego: one({ method: 'By negotiation', price: 700000 }),
  none: one({}), priceOnly: one({ price: 680000 }), ownWords: one({ method: 'Price by negotiation', price: 700000 }) };
out.lines = Object.fromEntries(Object.entries(lines).map(([k, h]) => [k, big(h) + ' / ' + howL(h)]));
expect(out.lines.asking === 'Asking price $720,000 / Listed 15 December 2026, 1 day on the market at 16 December 2026', 'Asking price, and one day: ' + out.lines.asking);
expect(out.lines.offers === 'Offers over $650,000 / ' && !/apv-comp-how/.test(lines.offers), 'Offers over; neither a listing date nor typed days: the line is left out: ' + out.lines.offers);
expect(out.lines.own === 'Buyer enquiry over $640,000 / ', 'Tim\'s own words carry the price');
expect(out.lines.deadline === 'Deadline sale / ' && out.lines.tender === 'Tender / ' && out.lines.nego === 'By negotiation / ' && out.lines.ownWords === 'Price by negotiation / ', 'deadline sale, tender and by negotiation: the method alone: ' + JSON.stringify(out.lines));
expect(out.lines.none === 'Price on request / ' && out.lines.priceOnly === 'Asking price $680,000 / ', 'no method and no price: "Price on request"; a price with no method: "Asking price": ' + out.lines.none + ' ' + out.lines.priceOnly);

// ── 4. days on the market ──
const typed = one({ method: 'Asking price', price: 700000, listed_on: '2026-11-20', days_on_market: 40 });
expect(howL(typed) === 'Listed 20 November 2026, 40 days on the market at 16 December 2026', 'Tim\'s typed days win: ' + howL(typed));
expect(howL(one({ method: 'Asking price', days_on_market: 26 })) === '26 days on the market at 16 December 2026', 'typed days and no date: "26 days on the market at ..."');
expect(howL(one({ method: 'Asking price', listed_on: '2026-12-20' })) === 'Listed 20 December 2026, 0 days on the market at 16 December 2026', 'a listing date after the appraisal\'s date: never negative');
const noDate = one({ method: 'Asking price', listed_on: '2026-12-01' }, recOf(0, { prepared_on: null }));
const todayNZ = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
expect(new RegExp('on the market at ' + new Date(todayNZ + 'T12:00:00').toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' }) + '$').test(howL(noDate)), 'a draft with no date of its own counts to today in New Zealand: ' + howL(noDate));
expect(NEW.daysOnMarket({ listed_on: '2026-11-20' }, '2026-12-16') === 26 && NEW.daysOnMarket({ listed_on: '2026-11-20', days_on_market: 3 }, '2026-12-16') === 3 && NEW.daysOnMarket({}, '2026-12-16') === null
  && NEW.daysOnMarket({ listed_on: '2026-12-20' }, '2026-12-16') === 0 && NEW.daysOnMarket({ listed_on: '2026-03-28' }, '2026-04-06') === 9, 'daysOnMarket: worked out, typed over, never negative, null when unknown, and right across the change of daylight saving');
// a sealed copy at look 11: the figure and its date exactly as sealed, never worked out again (the dates here would give 26)
const sealed = card(NEW.render(recOf(11), evOf([{ id: 'Z', status: 'listed', address: '8 Placeholder Place, Rbvale', method: 'Enquiries over', price: 695000, listed_on: '2026-11-20', days_on_market: 12, days_at: '2026-12-02', ring: 'suburb' }])), 'Z');
expect(howL(sealed) === 'Listed 20 November 2026, 12 days on the market at 2 December 2026', 'a sealed copy shows the days and date it was sealed with: ' + howL(sealed));
const sealedNone = card(NEW.render(recOf(11), evOf([{ id: 'Z', status: 'listed', address: '8 Placeholder Place, Rbvale', method: 'Auction', listed_on: '2026-11-20', ring: 'suburb' }])), 'Z');
expect(howL(sealedNone) === 'Listed 20 November 2026', 'a sealed copy with no days sealed never works them out: ' + howL(sealedNone));
// a look-11 copy already sealed in groups draws in the same order
expect([...NEW.render(recOf(11), evOf(NEW.grouped(C.filter(c => c.shown !== false)))).matchAll(/data-comp="([^"]+)" data-n="(\d+)"/g)].map(m => m[1] + m[2]).join() === 'S11,X12,S23,L14,L25', 'a sealed look-11 copy: the same groups and numbers');

// ── 5 and 6. the chart's words, look 11 ──
expect(/homes for sale now are squares/.test(live) && /For sale now<\/span>/.test(live.slice(live.indexOf('mk-legend'))), 'the chart\'s key and description say "For sale now"');
expect(/<p class="apv-note">2 comparables have no price or date to show, so they aren't on the chart\.<\/p>/.test(NEW.render(recOf(0), evOf(C.concat([{ id: 'L3', position: 7, status: 'listed', address: '7 Mock Avenue, Rbvale', method: 'Tender', price: 700000, listed_on: '2026-12-01', ring: 'suburb' }])))), 'a for-sale home with no price shown is counted in the note under the chart');

// ── 7. the checker's wording ──
const rule = NEW.compsRule([{ id: 'a', status: 'sold', address: 'RB 1 A Road', suburb: 'Rbvale', sold_on: '2026-12-01', price: 600000, ring: 'suburb' }], { today: '2026-12-16', suburb: 'Rbvale' }).items.map(x => x.kind + ':' + x.text);
out.rule = rule;
expect(rule.includes('err:Only 1 nearby sale of sold homes: at least five are needed. Add 4 more sold homes, from the same suburb first, then within 750 m, then 1.5 km.')
  && rule.includes('err:Only 1 true comparable sold: three sold homes are needed. Go further back in time until you find 2 more.')
  && rule.includes('info:No home for sale now is shown. Add any homes for sale that compete with this one: buyers will compare them. They are never counted as sales.'), 'the checker says plainly it counts sold homes, and prompts for a home for sale: ' + JSON.stringify(rule));
const rule2 = NEW.compsRule(C, { today: '2026-12-16', suburb: 'Rbvale' }).items.map(x => x.kind + ':' + x.text);
expect(!rule2.some(x => /No home for sale now/.test(x)) && rule2.some(x => /^err:Only 2 nearby sales of sold homes/.test(x)), 'with a home for sale shown, no prompt; for-sale homes are never counted: ' + JSON.stringify(rule2));
expect(/sold homes/.test(NEW.COMPS_RULE_LINE) && /never counted/.test(NEW.COMPS_RULE_LINE), 'the line above the checker says it counts sold homes');
// after the first review: his own words with "negotiation" anywhere never show a stored price or a square; a listed price method with no
// price leaves the large line out, and the checker asks for the price
expect(NEW.forSaleLine({ method: 'For sale by negotiation', price: 700000 }) === 'For sale by negotiation' && NEW.forSaleLine({ method: 'Negotiable', price: 700000 }) === 'Negotiable' && NEW.noPrice('Set date of sale, auction on site') && !NEW.noPrice('Buyer enquiry over'),
  'a no-price word anywhere in his own words hides a stored price');
expect(NEW.forSaleLine({ method: 'Asking price' }) === '' && NEW.forSaleLine({ method: ' enquiries  over ', price: 0 }) === '' && NEW.forSaleLine({ method: 'Set date of sale' }) === 'Set date of sale', 'a listed price method with no price: no large line; his own words alone still show');
// after the second review: the plural, the dotted and the spelt-out forms hide a price too; a word that only qualifies a price does not
['Tenders close 12 December', 'P.O.A.', 'POA', 'Price on application', 'EOI', 'Auctions on site', 'By neg', 'Set date of sale', 'Set sale date', 'Deadline sale', 'Deadline private treaty', 'Negotiable', 'Price by negotiation', 'Sale by deadline']
  .forEach(m => expect(NEW.noPrice(m) && NEW.forSaleLine({ method: m, price: 700000 }) === m, '"' + m + '" shows no price: ' + NEW.forSaleLine({ method: m, price: 700000 })));
['Asking price, negotiable', 'Offers over, vendor negotiable', 'No deadline, enquiries over', 'Buyer enquiry over', 'Enquiries over', 'Buyer budget from', 'Tenderly presented, asking']
  .forEach(m => expect(!NEW.noPrice(m) && NEW.forSaleLine({ method: m, price: 700000 }) === m + ' $700,000', '"' + m + '" keeps its price: ' + NEW.forSaleLine({ method: m, price: 700000 })));
// after the third review: spaces or a line break inside the words (an imported listing) change nothing, so the card and the graph agree
expect(NEW.noPrice('Price on  application') && NEW.noPrice('price on\napplication') && NEW.noPrice('E.O.I.') && NEW.forSaleLine({ method: 'Price on  application', price: 700000 }) === 'Price on application', 'inner spaces and line breaks are squeezed before the no-price check');
const gapped = NEW.render(recOf(0), { comps: [{ id: 'G1', position: 1, status: 'sold', address: '12 Sample Street, Rbvale', suburb: 'Rbvale', price: 742000, sold_on: '2026-10-28', ring: 'suburb' }, { id: 'G2', position: 2, status: 'listed', address: '8 Placeholder Place, Rbvale', suburb: 'Rbvale', method: 'Price on  application', price: 713000, listed_on: '2026-11-20', ring: 'suburb' }], photos: {}, months: [] });
expect(/One comparable has no price or date to show/.test(gapped) && !/\$713,000/.test(gapped), 'a home for sale by "Price on  application" (two spaces) has no square and no price anywhere on the page');
const bare = NEW.render(recOf(0), { comps: [{ id: 'B1', position: 1, status: 'listed', address: '8 Placeholder Place, Rbvale', suburb: 'Rbvale', method: 'Enquiries over', listed_on: '2026-11-20', ring: 'suburb' }], photos: {}, months: [] });
expect(!/apv-comp-price/.test(bare) && /Listed 20 November 2026, 26 days on the market at 16 December 2026/.test(bare), 'on the page, "Enquiries over" with no price shows no large line, and the listed line stays');
const rule3 = NEW.compsRule([{ id: 'b', status: 'listed', address: 'RB 2 B Road', suburb: 'Rbvale', method: 'Offers over', ring: 'suburb' }, { id: 'c', status: 'listed', address: 'RB 3 C Road', suburb: 'Rbvale', method: 'Auction', ring: 'suburb' }], { today: '2026-12-16', suburb: 'Rbvale' }).items.map(x => x.kind + ':' + x.text);
expect(rule3.filter(x => /^warn:Add the advertised price for /.test(x)).join('|') === 'warn:Add the advertised price for RB 2 B Road, or choose a marketing method without one. Until then its card shows no price line.', 'the checker asks for the price of a price method with none, and not for an auction: ' + JSON.stringify(rule3));
// no em dashes anywhere new
expect(!/—/.test([live, NEW.FOR_SALE_LEDE, NEW.SALES_LEDE, NEW.COMPS_RULE_LINE].join('')), 'no em dash');

console.log(JSON.stringify({ out, errs }, null, 1));
