// The comparison scale's drawing for the vendor (066, look 12, Tim, 16 December 2026), run in Node with no browser and made-up homes only.
// Covers: (1) a copy sealed at look 11 or below draws EXACTLY as it did before this change, byte for byte, against the frozen copy of the
// drawing at b34e535 (tests/files/appraisal-core-b34e535.js), for every look from 1 to 11, even when its comparables carry a step and
// chips; and a live page with no step set draws exactly as b34e535's live page did; (2) look 12: the tag for each of the seven steps,
// only beside a comparison that is shown (ticked and not empty), none with no step, none for a step out of range; (3) vendorComp: the
// step only with a shown comparison, the chips never, and no chip text anywhere in what is drawn; (4) the two chip lists in Tim's order,
// registered as tap lists and nowhere else; (5) the never-named pattern: the three standard chips and his own words for the same issues,
// and nothing else on the lists.
const fs = require('fs'), path = require('path'), vm = require('vm');
const errs = [], out = {};
const expect = (c, m) => { if (!c) errs.push(m); };
const SRC = path.join(__dirname, '..', 'src'), FILES = path.join(__dirname, 'files');
const ctxOf = () => vm.createContext({ window: {}, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set });
function load(core) { const ctx = ctxOf(); vm.runInContext(fs.readFileSync(path.join(SRC, 'market-core.js'), 'utf8'), ctx); vm.runInContext(fs.readFileSync(core, 'utf8'), ctx); return ctx.window.APPR; }
const NEW = load(path.join(SRC, 'appraisal-core.js')), OLD = load(path.join(FILES, 'appraisal-core-b34e535.js'));
const PL = (() => { const ctx = ctxOf(); vm.runInContext(fs.readFileSync(path.join(SRC, 'property-lists.js'), 'utf8'), ctx); return ctx.window.PLISTS; })();
const cat = { PACKAGES: { digital: { name: 'Digital', price: 1500, tagline: 'Online first.', items: { TM: 1 } } }, ITEMS: {}, CATALOGUE: [{ items: [{ name: 'Professional photos' }] }] };
const ranges = [{ key: 'A', option: 'Your home', low: 640000, high: 700000 }];
const SETUP = { v: 1, suburb: 'Saint Clair', note: 'Thanks for having me.', preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'deadline', plan: 'digital', market: false };
const w = NEW.writeStandard(SETUP, ranges, { address: '4 Example Road, Saint Clair', preparedOn: '2026-12-16', cat });
const recOf = look => Object.assign({ title: w.title, address: '4 Example Road, Saint Clair', prepared_on: '2026-12-16', setup: SETUP, fields: w.fields, sections: w.sections }, look ? { look } : {});
const TAGS = { '-3': 'This home has a clear edge', '-2': 'This home has the edge', '-1': 'This home has a slight edge', '0': 'Much alike', '1': 'Yours has a slight edge', '2': 'Yours has the edge', '3': 'Yours has a clear edge' };
const CHIPS = ['Renovated kitchen', 'Views', 'Drainage issues', 'Character bay window'];
const base = [
  { id: 'S1', position: 1, status: 'sold', address: '12 Sample Street, Saint Clair', suburb: 'Saint Clair', price: 742000, sold_on: '2026-10-28', method: 'Deadline sale', days_to_sell: 19, ring: 'suburb', bedrooms: 2, compare_text: 'This home is much like yours.', compare_ticked: true },
  { id: 'S2', position: 2, status: 'sold', address: '5 Example Terrace, Saint Clair', suburb: 'Saint Clair', price: 655000, sold_on: '2026-09-14', ring: '750m', compare_text: 'Unticked words about yours.', compare_ticked: false },
  { id: 'S3', position: 3, status: 'sold', address: '20 Model Road, Saint Clair', suburb: 'Saint Clair', price: 610000, sold_on: '2026-11-02', ring: 'suburb', compare_text: '   ', compare_ticked: true },
  { id: 'L1', position: 4, status: 'listed', address: '8 Placeholder Place, Saint Clair', suburb: 'Saint Clair', price: 695000, method: 'Enquiries over', listed_on: '2026-11-20', ring: '750m', compare_text: 'Buyers will weigh this home against yours.', compare_ticked: true }];
const withScale = (step, o) => base.map(c => Object.assign({}, c, { compare_step: step, compare_lifted: ['Renovated kitchen', 'Views', 'Character bay window'], compare_held: ['Drainage issues'] }, o || {}));
const evOf = comps => ({ comps, photos: {}, months: [], market: false, subject: { bedrooms: 3, bathrooms: 1, floor_m2: 118 } });
const tags = h => Object.fromEntries([...h.matchAll(/<article class="apv-comp[^"]*" data-comp="([^"]+)"[\s\S]*?<\/article>/g)].map(m => [m[1], ((/<span class="apv-tag edge" data-step="(-?\d)">([^<]*)<\/span>/.exec(m[0]) || [])[2]) || '']));

// ── 1. look 11 and below: byte for byte as at b34e535, whatever the comparables carry ──
out.same = {};
const variants = { plain: base, stepped: withScale(-1), top: withScale(3), zero: withScale(0), strings: withScale('-2') };
for (let look = 1; look <= 11; look++) for (const [k, list] of Object.entries(variants)) {
  const a = OLD.render(recOf(look), evOf(list)), b = NEW.render(recOf(look), evOf(list));
  out.same[look + ':' + k] = a === b;
  if (a !== b) { let i = 0; while (a[i] === b[i]) i++; errs.push('look ' + look + ' (' + k + ') draws differently from before at: ' + JSON.stringify(a.slice(i - 80, i + 80)) + ' / ' + JSON.stringify(b.slice(i - 80, i + 80))); }
}
expect(Object.keys(out.same).length === 55 && Object.values(out.same).every(Boolean), 'every look from 1 to 11 draws byte for byte as at b34e535');
// a live page with no step set: exactly as b34e535's live page (look 11 then, 12 now)
// (118, look 16: a live page is two pages now, so the comparables themselves are compared)
const cards = h => (h.match(/<article class="apv-comp[\s\S]*?<\/article>/g) || []).join('');
expect(cards(OLD.render(recOf(0), evOf(base))) === cards(NEW.render(recOf(0), evOf(base))) && cards(NEW.render(recOf(0), evOf(base))).length > 500, 'a live page with no step set draws exactly as before');
expect(NEW.LOOK === 16 && NEW.sealedLook({ look: 15 }) === 15 && NEW.sealedLook({ look: 14 }) === 14 && NEW.sealedLook({ look: 13 }) === 13 && NEW.sealedLook({ look: 12 }) === 12 && NEW.sealedLook({ look: 11 }) === 11, 'the look is 16 (118): ' + NEW.LOOK);

// ── 2. look 12: the tag for each step, only beside a shown comparison ──
out.tags = {};
for (const s of Object.keys(TAGS)) {
  for (const look of [0, 12]) {
    const h = NEW.render(recOf(look), evOf(withScale(+s))), t = tags(h);
    out.tags[s + '@' + look] = t;
    expect(t.S1 === TAGS[s] && t.L1 === TAGS[s] && t.S2 === '' && t.S3 === '', 'step ' + s + (look ? ' sealed' : ' live') + ': the tag beside shown wording only: ' + JSON.stringify(t));
    expect(!CHIPS.some(x => h.includes(x)) && !/compare_lifted|compare_held/.test(h), 'step ' + s + ': no chip text anywhere in what is drawn');
  }
}
expect(Object.values(tags(NEW.render(recOf(0), evOf(withScale(null))))).every(x => x === ''), 'a ticked comparison with no step: no tag');
expect(Object.values(tags(NEW.render(recOf(0), evOf(withScale(4))))).every(x => x === '') && Object.values(tags(NEW.render(recOf(0), evOf(withScale(1.5))))).every(x => x === '') && Object.values(tags(NEW.render(recOf(0), evOf(withScale(true))))).every(x => x === ''), 'a step out of range, not whole, or not a number: no tag');
// the tag sits after the other pills, in the same line
const h12 = NEW.render(recOf(0), evOf(withScale(1)));
expect(/<p class="apv-comp-tags">(?:(?!<\/p>)[\s\S])*<span class="apv-tag near">[^<]*<\/span><span class="apv-tag edge" data-step="1">Yours has a slight edge<\/span><\/p>/.test(h12), 'the tag is the last pill on the card\'s pill line');
expect(JSON.stringify(NEW.EDGE_TAGS) === JSON.stringify(TAGS) && NEW.edgeTag(-1) === TAGS['-1'] && NEW.edgeTag('2') === TAGS['2'] && NEW.edgeTag(null) === '' && NEW.edgeTag(undefined) === '' && NEW.edgeTag(-4) === '', 'the shared tag words');

// ── 3. vendorComp: the step only with a shown comparison, never a chip ──
const vc = withScale(-2).map(NEW.vendorComp); out.vc = vc.map(x => x.id + ':' + (x.compare_step === undefined ? '-' : x.compare_step));
expect(out.vc.join() === 'S1:-2,S2:-,S3:-,L1:-2' && vc.every(x => !('compare_lifted' in x) && !('compare_held' in x) && !('private_note' in x)), 'vendorComp passes the step only with shown wording, and never the chips: ' + out.vc);
expect(NEW.VENDOR_COMP.includes('compare_step') && !NEW.VENDOR_COMP.includes('compare_lifted') && !NEW.VENDOR_COMP.includes('compare_held'), 'the vendor\'s fields: the step, never the chips');

// ── 4. the two chip lists ──
const LIFT = ['Superior presentation', 'Renovated kitchen', 'Renovated bathroom', 'Sunny or sheltered', 'Indoor-outdoor flow', 'Garage, sleepout, extras', 'Superior location', 'Views', 'Outdoor living'];
const HELD = ['Access', 'Steep driveway', 'Dilapidation (kitchen, bathroom)', 'Dated or original', 'Unusual spaces or rooms', 'Too little living for the bedrooms', 'Parking', 'Building issues', 'Consenting issues', 'Drainage issues'];
expect(JSON.stringify(PL.COMP_LIFTED) === JSON.stringify(LIFT) && JSON.stringify(PL.COMP_HELD) === JSON.stringify(HELD), 'the two lists, in Tim\'s order');
expect(PL.LISTS.comp_lifted === PL.COMP_LIFTED && PL.LISTS.comp_held === PL.COMP_HELD && ['comp_lifted', 'comp_held'].every(k => /^[a-z][a-z_]{1,40}$/.test(k)), 'registered as tap lists comp_lifted and comp_held (names tap_list_extras accepts)');
expect(!PL.FACTS.some(f => /^comp_/.test(f[0]) || f[3] === PL.COMP_LIFTED || f[3] === PL.COMP_HELD) && !PL.FACT_GROUPS.some(g => g[1].some(k => /^comp_/.test(k))), 'never among the property profile\'s facts or groups (the First visit and profile screens draw those)');
// nothing in the pages walks every tap list, so the two lists show only on the Comparables screen
const app = fs.readFileSync(path.join(SRC, 'app.js'), 'utf8'), fvc = fs.readFileSync(path.join(SRC, 'fv-core.js'), 'utf8');
expect(!/PLISTS\.LISTS|\.LISTS\)/.test(app + fvc) && (app.match(/PLISTS\.COMP_(LIFTED|HELD)/g) || []).length >= 2, 'no page iterates all the tap lists; the chip lists are used by the Comparables screen');

// ── 5. the never-named patterns: a core list (both sides, and a draft's own words) and a wider one for what held a home back ──
const NN = NEW.NEVER_NAMED, NH = NEW.neverHeld;
out.never = HELD.concat(LIFT).filter(x => NN.test(x));
expect(HELD.concat(LIFT).filter(x => NH(x)).join('|') === out.never.join('|'), 'the wider held-back list catches no other standard chip');
expect(out.never.join('|') === 'Building issues|Consenting issues|Drainage issues', 'of the standard chips, only the three are never named: ' + out.never.join('|'));
const own = ['Leaky roof', 'Unconsented sleepout', 'Flood zone', 'Weathertightness', 'Structural work needed', 'Foundations', 'Subsidence', 'Non-compliant deck', 'Drains block', 'Code compliance missing', 'Building work', 'Leaking gutters', 'Drained badly',
  'Unpermitted sleepout', 'No CCC', 'Sewer line issues', 'Stormwater', 'Council sign-off missing', 'Rotten piles', 'Re-piling needed', 'Repiled', 'Retaining wall failing', 'Earthquake-prone', 'Seismic rating', 'Asbestos', 'Meth contamination', 'Mouldy bathroom', 'Mold', 'Rot in the sills', 'Septic tank', 'Borer', 'Damp', 'Defective cladding', 'Cracked walls', 'Illegal flat', 'No permit',
  // after the second review
  'Water ingress', 'Wet basement', 'Moisture issues', 'Water damage', 'Land slip', 'Landslip', 'Slip-prone section', 'Unstable ground', 'Sinking', 'Subsided', 'Uneven floors', 'Needs re-stumping', 'Stumps', 'Monolithic cladding', 'Plaster cladding', 'Roof needs replacing', 'Not to code', 'LIM issues', 'Notice to fix', 'Old wiring', 'Soak hole', 'Gully trap', 'Blocked pipes', 'Plumbing problems', 'EQC claim', 'Quake damage', 'Uninsurable', 'Requires remediation', 'P lab', 'P-lab', 'Bowing walls', 'Out of plumb', 'Council requisition', 'Council issues',
  // after the third review
  "Builder's report", 'Builders report', 'Unauthorised work', 'DIY extension', 'Owner-built', 'Unlevel floors', 'Sloping floors', 'Sagging floor', 'Out of level', 'Sunken', 'Movement in the walls', 'Underpinning', 'Rewire needed', 'Liquefaction', 'Hazard zone', 'Wet underfloor', 'Water under the house', 'Ponding', 'Water pooling', 'Condensation', 'Spouting', 'Downpipes', 'Chimney damage', 'Scrim', 'Harditex', 'Insurance issues', "Can't insure"];
const ok = ['Sloping section', 'Rebuilt kitchen', 'Consensus', 'Flooring tired', 'Leakproof? no such word', 'Floodlights', 'Rebuildings', 'Method of sale', 'Rotary clothesline', 'Pilot light', 'Permitting sun', 'Crackers', 'Dampier outlook', 'Busy road', 'Small section', 'Shared driveway', 'Road noise', 'Limited outlook', 'Slippery path', 'Uneven section', 'Council flats nearby', 'Roofline', 'Pipeline of work', 'Stumpy hedge? no', 'Sinkings', 'Wireless', 'Proofed', 'Wire fence', 'Sloping section', 'Neighbours close', 'State housing nearby', 'Busy road nearby', 'Limited parking'];
out.ownNever = own.filter(x => !NH(x)); out.okNever = ok.filter(x => NH(x));
expect(!out.ownNever.length, 'his own words for the same issues are never named too: ' + out.ownNever);
expect(!out.okNever.length, 'whole words only (a near word is left alone): ' + out.okNever.join('|'));
expect(!/\(\?<[=!]/.test(NN.source) && !/\(\?<[=!]/.test(NEW.NEVER_HELD.source), 'no lookbehind');
// what LIFTED a home, and a draft's own words, are read by the core list only: good news stays, and a plain phrase is not mistaken
const liftKept = ['New roof', 'Rewired', 'Recently re-piled', 'Flooded with light', 'Floods with sun', 'Flooded in light', 'Floods of light', 'Flooded by sun', 'Flooded with natural light', 'Flooded with lovely light', 'Floods in the evening light', 'Floods with sunlight', 'Flooded with sunny rooms', 'Floods with lights', 'Cracking views', 'Retaining its character', 'Council pool nearby', 'Piles of storage', 'New cladding', 'Replumbed'];
const liftOut = ['Flooding in the sunroom', 'Floods on Sundays', 'New drains', 'Fully consented', 'No leaks', 'Building platform', 'Rot-free', 'Flooding fixed', 'Flood-free', 'Flooded in 2015', 'Floods in winter'];
out.liftKept = liftKept.filter(x => NN.test(x)); out.liftOut = liftOut.filter(x => !NN.test(x));
expect(!out.liftKept.length, 'the core list leaves good news and plain phrases alone: ' + out.liftKept.join('|'));
expect(!out.liftOut.length, 'the core list still catches a building, consent or drainage word on the lifted side: ' + out.liftOut.join('|'));
expect(liftKept.filter(x => NH(x)).length >= 5, 'the wider list is wider (so it is used only for what held a home back)');
// what a held-back reason becomes: only "buyers allowed for some work" (work), left out (out), or sent in soft words ('')
const HK = NEW.heldKind;
const kOut = ['Building site next door', 'Next to a building site', 'New building next door', 'Apartment building', 'Flood zone', 'Flood plain', 'Pile of junk', 'Piled rubbish', 'Earthquake-prone', 'Slip-prone section', 'Hazard zone', 'Liquefaction', 'Insurance issues', "Can't insure", 'Uninsurable',
  // after the fourth review: floods, slips and the like are hazards, never "some work"
  'Flooding', 'Floods in heavy rain', 'Flooded in 2015', 'Landslip', 'Land slip', 'Unstable ground', 'Coastal erosion', 'Tsunami zone', 'Contaminated land', 'Contaminated site', 'Near the drain',
  // after the fifth review
  'Seismic risk', 'Low-lying', 'High water table', 'Storm surge', 'Rockfall risk', 'Floods in light rain', 'Flooded in the light rain',
  // after the sixth review
  'Ground is unstable', 'Unstable', 'Unstable site', 'Low lying section', 'Storm-surge risk', 'Rock-fall risk', 'Sea-level rise', 'Sea level rise', 'Flooded with light showers', 'Floods in light drizzle'];
const kWork = ['Building issues', 'Consenting issues', 'Drainage issues', 'Leaky roof', 'Unconsented sleepout', 'Drainage issues on the section', 'Roof needs replacing', 'Old wiring', 'Rotten piles', 'Retaining wall failing', "Builder's report", 'Not to code', 'Asbestos on site', 'Unconsented work on site', 'Weathertightness risk', 'Leak-prone roof', 'Damp-prone', 'Retaining wall at risk', 'Subsidence', 'Leaky roof near the chimney', 'Rotten piles near the deck', 'Unstable retaining wall', 'Unstable foundations', 'Unstable deck'];
const kSent = ['Access', 'Steep driveway', 'Dated or original', 'Parking', 'Busy road nearby', 'Neighbours close', 'Small section', 'Road noise'];
out.kinds = { out: kOut.filter(x => HK(x) !== 'out'), work: kWork.filter(x => HK(x) !== 'work'), sent: kSent.filter(x => HK(x) !== '') };
expect(!out.kinds.out.length, 'a reason about a hazard, the neighbours or insurance is left out, never called work: ' + out.kinds.out.join('|'));
expect(!out.kinds.work.length, 'a building, consent or drainage reason becomes only "some work": ' + out.kinds.work.join('|'));
expect(!out.kinds.sent.length, 'an ordinary reason is sent: ' + out.kinds.sent.join('|'));
expect(HELD.concat(LIFT).every(x => HK(x) !== 'out') && !/\(\?<[=!]/.test(NEW.HELD_OUT.source), 'no standard chip is left out; no lookbehind');

console.log(JSON.stringify(Object.assign({ tagsSample: out.tags['-1@0'], vc: out.vc, never: out.never }, { errs }), null, 1));
