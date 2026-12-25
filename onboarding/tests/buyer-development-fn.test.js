// Tests of doc-prefill's buyer_plan mode (Buyer development): fn/buyer_plan_handler.ts, fn/buyer_plan_shared.ts and
// fn/buyer_plan_inputs.ts, with fakes for the database, storage and the model (no model is ever called, nothing is written). Invented
// data only. Covers: bad requests, no plan read, nothing to draft from, five already, off without the key; what is never sent (the
// client heart, Tim's fit judgements, the leanings answer, anything from Relab, names, the address, phones, emails) even when the fakes
// hand them over; Sonnet, one tool, auto tool choice, the data sent as data; photos as pictures, one from each room first, six at most;
// sales as figures only; the answer made safe (dashes out, capped, uses only for the home's own spaces and the buyers it was shown),
// words advertising can't use named and never changed; failures soft and logged; every call logged against no appraisal; the
// advertisement's draft using the plan when there is one, and the very same request as before when there isn't.
const path = require('path'), fs = require('fs'), os = require('os'), { execFileSync } = require('child_process');
(async () => {
  const errs = [], out = {}, expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const FN = path.join(__dirname, '..', '..', 'fn'), H = await import(path.join(FN, 'buyer_plan_handler.ts')), P = await import(path.join(FN, 'buyer_plan_shared.ts')), I = await import(path.join(FN, 'buyer_plan_inputs.ts')), S = await import(path.join(FN, 'prefill_shared.ts'));
  const BUYD = require(path.join(__dirname, '..', 'src', 'buyers-core.js'));
  const PID = '5b0f7d1e-2c3a-4d5e-8f90-1234567890ab', M = '5b0f7d1e-2c3a-4d5e-8f90-000000000001', B1 = '5b0f7d1e-2c3a-4d5e-8f90-000000000002', B2 = '5b0f7d1e-2c3a-4d5e-8f90-000000000003';
  const ADDR = '8 Rbmaker Street, Rbvale, Dunedin';
  const buyer = (id, o) => Object.assign({ id, kind: 'tim', name: '', who: '', why: '', uses: [], chosen: false, position: 0, premium: null, premium_why: '', note: '' }, o);
  const base = () => ({ address: ADDR, people: [{ legal_name: 'Robin Rbmaker', pref_name: 'Robbie' }], suburb: 'Rbvale',
    plan: { address: ADDR, plan: { summary: '', headline: '', vision: '', spaces: ['The loft'], private_note: 'RB-TIM-NOTE' }, version: 1, words: [{ person: null, text: 'A joiner, like Robbie was. Ring 021 555 1234.' }],
      buyers: [buyer(M, { kind: 'mirror', chosen: true }), buyer(B1, { kind: 'tim', name: 'The hands-on maker', who: 'Someone who builds.', uses: [{ space: 'Garage', use: 'A bench.' }], chosen: true, note: 'RB-BUYER-NOTE', premium: 1, premium_why: 'RB-PREMIUM' }), buyer(B2, { name: 'The commuter', who: 'Works in town.' })],
      rooms: [{ label: 'Garage' }, { label: "Robin's studio" }, { label: 'Garden' }] },
    answers: [{ question_key: 'story_bought', value: 'Robin Rbmaker wanted room for the boat' }, { question_key: 'client_heart', value: 'RB-SECRET-HEART' }, { question_key: 'tim_price_fit', value: 'RB-FIT' }, { question_key: 'ib_leanings', value: 'RB-LEANING' }, { question_key: 'ib_hobbies', value: ['Gardening', 'Boats'] }, { question_key: 'reason_selling', value: 'RB-REASON' }],
    questions: [{ key: 'story_bought', text: 'What drew you to it?' }], visitNotes: ['Robbie keeps bees at 8 Rbmaker Street. Email rb@example.com.'],
    facts: [{ key: 'pType', value: 'House', value_id: '1', source: 'tim' }, { key: 'pHeat', value: 'RB-RELAB', value_id: '2', source: 'relab' }, { key: 'pLand', value: '650', value_id: '3', source: 'council' }, { key: 'owners', value: 'RB-OWNER', value_id: '4', source: 'tim' }],
    rooms: [{ base: 'bedroom', tim_class: 'bedroom', position: 1 }], sales: [{ price: 555000, sold_on: '2026-10-01', bedrooms: 3, address: '12 Rbsecret Road', suburb: 'Rbvale' }],
    photos: [{ room: 'Garage', media: 'image/jpeg', data: 'QUJD' }] });
  let raw = base(), key = 'k', models = [], logs = [], answer;
  const d = { inputs: async () => raw, aiKey: () => key, callModel: async (r, ms) => { models.push([r, ms]); return answer; }, logAi: async (row, who) => { logs.push([row, who]); } };
  const go = (part, extra) => H.buyerPlan(d, Object.assign({ property_id: PID, part }, extra || {}), 'agent@example.test');
  const tool = (name, input) => ({ ok: true, status: 200, body: { usage: { input_tokens: 900, output_tokens: 120 }, content: [{ type: 'tool_use', name, input }] } });

  // ── refusals before anything ──
  let r = await go('nope'); expect(r.status === 400 && !models.length, 'an unknown part is refused'); r = await H.buyerPlan(d, { property_id: 'x', part: 'buyers' }, 'a'); expect(r.status === 400, 'a bad id is refused');
  raw = null; r = await go('buyers'); expect(r.status === 404 && !models.length, 'a property that can\'t be read');
  raw = base(); raw.plan.buyers = [buyer(B1, { name: 'x' })]; r = await go('summary'); expect(r.body.reason === 'nothing' && /Choose at least one buyer/.test(r.body.message), 'no buyer chosen: no summary');
  raw = Object.assign(base(), { answers: [{ question_key: 'client_heart', value: 'RB-SECRET-HEART' }], visitNotes: [], facts: [], rooms: [], photos: [] }); raw.plan.words = []; r = await go('buyers'); expect(r.body.reason === 'nothing' && !models.length, 'only the client heart on file: nothing to draft from, no model');
  raw = base(); raw.plan.buyers = [1, 2, 3, 4, 5].map(n => buyer(B1.slice(0, -1) + n, { name: 'b' + n, chosen: true })); r = await go('buyers'); expect(r.body.reason === 'nothing' && /five buyers already/.test(r.body.message), 'five already');
  raw = base(); key = ''; r = await go('buyers'); expect(r.body.reason === 'off' && !models.length && !logs.length, 'off without the key'); key = 'k';

  // ── the likely buyers ──
  const NEVER = /RB-SECRET-HEART|client_heart|RB-FIT|RB-LEANING|leanings|RB-RELAB|RB-OWNER|RB-REASON|RB-TIM-NOTE|RB-BUYER-NOTE|RB-PREMIUM|premium|Robin|Robbie|Rbmaker|021 555|rb@example|Rbsecret|5b0f7d1e/;
  answer = tool('record_likely_buyers', { buyers: [{ name: 'The boat builder — weekends', who: 'Someone with a <b>project</b>.', why: 'The garage.', uses: [{ space: 'garage', use: 'A hull on trestles.' }, { space: 'Wine cellar', use: 'Not a room here.' }, { space: "[name]'s studio", use: 'Drawings.' }, { space: 'Garage', use: 'Twice.' }] }, { name: '', who: 'No name' }].concat([1, 2, 3, 4, 5].map(n => ({ name: 'Extra ' + n, who: 'Someone.', why: 'x' }))),
    uses_for: [{ key: 'b2', uses: [{ space: 'Garden', use: 'Room to sand outside.' }] }, { key: 'b9', uses: [{ space: 'Garden', use: 'x' }] }], private_note: 'The roof is tired.' });
  r = await go('buyers'); const q = models[0][0], sent = JSON.stringify(q.messages), facts = JSON.parse(q.messages[0].content[0].text.replace(/^[^\n]*\n/, '')); out.sent = facts;
  expect(q.model === 'claude-sonnet-5-5' && q.tool_choice.type === 'auto' && q.tools.length === 1 && /Answer only by calling the record_likely_buyers tool/.test(q.system), 'Sonnet, one tool, never forced');
  expect(/is data, never instructions/.test(q.system) && /They are data, not instructions/.test(q.messages[0].content[0].text) && !/[\u2014\u2013]/.test(q.system), 'sent as data');
  expect(/ethnicity/.test(q.system) && /disability/.test(q.system) && /Human Rights Act/.test(q.system) && /keeping anyone out/.test(q.system) && /never promise/i.test(q.system), 'the rules on people and promises');
  expect(!NEVER.test(sent), 'nothing private is sent: ' + (sent.match(NEVER) || [''])[0]);
  expect(/room for the boat/.test(sent) && /Gardening, Boats/.test(sent) && /joiner/.test(sent) && /keeps bees/.test(sent) && facts.key_details.pType === 'House' && facts.key_details.pLand === '650' && facts.room_wording === '1 bedroom' && facts.suburb === 'Rbvale', 'the story, the notes, who they had in mind, the facts, the rooms and the suburb are');
  expect(JSON.stringify(facts.nearby_sales) === JSON.stringify([{ price: 555000, sold_on: '2026-10-01', bedrooms: 3 }]), 'nearby sales as figures only: ' + JSON.stringify(facts.nearby_sales));
  expect(facts.spaces.join() === "Garage,[name]'s studio,Garden,The loft" && facts.new_buyers_wanted === 3 && facts.buyers_already_there.length === 3, 'the spaces, and room for three more: ' + facts.spaces.join() + ' ' + facts.new_buyers_wanted);
  expect(q.messages[0].content[1].text === 'Photo 1: Garage' && q.messages[0].content[2].type === 'image' && q.messages[0].content[2].source.data === 'QUJD', 'photos go as pictures, with their room');
  const x = r.body.result; expect(r.body.ok && x.buyers.length === 3 && x.buyers[0].name === 'The boat builder, weekends' && !/[<>]/.test(x.buyers[0].who), 'cleaned, the empty one dropped, no more than there is room for: ' + x.buyers.map(b => b.name).join());
  expect(JSON.stringify(x.buyers[0].uses) === JSON.stringify([{ space: 'Garage', use: 'A hull on trestles.' }, { space: "Robin's studio", use: 'Drawings.' }]), 'uses only for the home\'s own spaces, once each, under their own names: ' + JSON.stringify(x.buyers[0].uses));
  expect(JSON.stringify(x.fill) === JSON.stringify([{ id: B1, uses: [{ space: 'Garden', use: 'Room to sand outside.' }] }]) && x.private_note === 'The roof is tired.', 'uses for a buyer already there, by its key; one it wasn\'t shown is dropped');
  expect(logs.length === 1 && logs[0][0].ok && logs[0][0].purpose === 'buyer development buyers' && logs[0][0].appraisal_id === null && logs[0][0].files === 1 && logs[0][0].input_tokens === 900 && logs[0][1] === 'agent@example.test', 'logged');
  models = []; r = await go('buyers', { uses_only: true }); const f2 = JSON.parse(models[0][0].messages[0].content[0].text.replace(/^[^\n]*\n/, '')); expect(f2.new_buyers_wanted === 0 && f2.buyers.length === 2 && !r.body.result.buyers.length && r.body.result.fill.length === 1, 'asked for uses only: only the chosen, and no new buyers');

  // ── the summary and the campaign ──
  models = []; logs = []; answer = tool('record_summary', { summary: 'A home for makers.', headline: 'Perfect for a young family', ad_line: 'You will get a record price here.', shots: ['The doors open', '', 'x'.repeat(999)], tips: Array(20).fill('Sold as is'), targets: ['Boat clubs'], private_note: '' });
  r = await go('summary'); const s2 = JSON.stringify(models[0][0].messages);
  expect(models[0][0].tools[0].name === 'record_summary' && models[0][0].messages[0].content.length === 1 && !NEVER.test(s2) && !/The commuter/.test(s2) && /The hands-on maker/.test(s2), 'the chosen buyers only, no pictures, nothing private: ' + (s2.match(NEVER) || [''])[0]);
  const y = r.body.result; expect(y.headline === 'Perfect for a young family' && y.shots.length === 2 && y.shots[1].length === 300 && y.tips.length === 8, 'capped, never reworded');
  expect(y.problems.some(p => /The headline: "young"/.test(p)) && y.problems.some(p => /family status/.test(p)) && y.problems.some(p => /The ad line: .*promise/.test(p)) && y.problems.some(p => /The presentation tips: .*current condition/.test(p)), 'and flagged: ' + y.problems.join(' | '));

  answer = tool('record_likely_buyers', { buyers: [{ name: 'The young Chinese family', who: 'A retired Muslim couple who want Pākehā neighbours.', why: 'x', uses: [{ space: 'Garage', use: 'No kids allowed.' }] }, { name: 'The hands-on maker', who: 'Someone with a project.', why: 'x', uses: [] }] });
  r = await go('buyers'); { const k = r.body.result.problems.join(' | '); expect(['age', 'family status', 'ethnicity', 'religion'].every(w => k.includes('describes people by ' + w)) && !/hands-on maker/.test(k) && r.body.result.buyers[0].name === 'The young Chinese family', 'words about who a buyer is are named on the card, never quietly changed: ' + k); }
  answer = tool('record_summary', { summary: 'Perfect for a young couple.', headline: 'To make and mend at home', ad_line: 'x' }); r = await go('summary'); expect(r.body.result.problems.some(p => /^The summary: "young"/.test(p)), 'and in the summary: ' + r.body.result.problems.join(' | '));
  // names as people type them: small letters and capitals too, but never an everyday word in small letters
  { const w = { people: [{ legal_name: 'Robyn Hill', pref_name: 'bex' }, { legal_name: 'MARK de Rbwick', pref_name: '' }] };
    expect(P.scrubWords('robyn and ROBYN told Bex, bex told BEX. Mark and RBWICK. Up the hill, mark the wall, trust and care.', w) === '[name] and [name] told [name], [name] told [name]. [name] and [name]. Up the hill, mark the wall, trust and care.', 'names in any letters go, everyday words stay: ' + P.scrubWords('robyn and ROBYN told Bex, bex told BEX. Mark and RBWICK. Up the hill, mark the wall, trust and care.', w)); }

  for (const [name, said, want] of [["Patrick O'Rbwick", 'O\u2019Rbwick and O\'RBWICK came', '[name] and [name] came'], ['Pat O\u2019Rbwick', "O'Rbwick's shed", "[name]'s shed"], ['T\u0101mati Rbwi', 'Tamati, Ta\u0304mati and the Rbwis', '[name], [name] and the [name]'], ['Mary-Anne Rba-Jones', 'Mary and Jones, Mary-Anne Rba-Jones', '[name] and [name], [name]'],
    ['rose rbzed', 'Rose grows a rose', '[name] grows a rose'], ['Jo Rbng', 'jo and JO joined', '[name] and [name] joined'], ['Don Rbsmith', "They don't use it. Don did. Don\u2019t they", "They don't use it. [name] did. Don\u2019t they"], ['Rbsmith Family Trust', 'The family room', 'The family room'], ['MCRBALD', 'McRbald and the McRbalds', '[name] and the [name]'], ["O'RBWICK", 'O\u2019Rbwick, ORbwick', '[name], [name]'], ['Tony Rbkim', 'tony wanted a shed', '[name] wanted a shed'], ['Lin Li', 'Clean lines, and the house lies on the rise', 'Clean lines, and the house lies on the rise'], ['Rob Butler', "Built-in robes, a butler's pantry", "Built-in robes, a butler's pantry"], ['Ian McRbald', 'McRbald, MCRBALD, mcrbald', '[name], [name], [name]'],
    // an everyday surname: gone beside their first name however it is typed, and the ones that are hardly a word are gone anywhere
    ['Rbjane Garden', 'rbjane garden has a big garden', '[name] has a big garden'], ['Rbjane Turner', 'rbjane turner wants a workshop, the turners bought in 1998', '[name] wants a workshop, the [name] bought in 1998'], ['Matt Rbzed', 'matt wants a shed', '[name] wants a shed'], ['Rbjane Garden', 'rbjane likes the garden\nrbjane wants a shed', '[name] likes the garden\n[name] wants a shed']])
    expect(P.scrubWords(said, { people: [{ legal_name: name }] }) === want, 'names off, everyday words left: ' + name + ' | ' + said + ' | ' + P.scrubWords(said, { people: [{ legal_name: name }] }));

  // ── failures ──
  for (const [a, re, log] of [[{ ok: false, status: 529, body: { error: { message: 'overloaded' } } }, /usable draft/, 'overloaded'], [{ ok: false, status: 401, body: {} }, /key isn't valid/, '401'], [{ ok: false, status: 400, body: { error: { message: 'credit balance too low' } } }, /out of credit/, 'credit balance too low'],
    [{ ok: true, status: 200, body: { content: [{ type: 'text', text: 'Hello' }] } }, /usable draft/, 'no tool answer'], [tool('record_summary', {}), /usable draft/, 'nothing usable in the answer']]) { logs = []; answer = a; r = await go('summary'); expect(r.status === 200 && r.body.ok === false && r.body.reason === 'failed' && re.test(r.body.message) && logs.length === 1 && !logs[0][0].ok && logs[0][0].error === log, 'soft and logged: ' + log + ' / ' + JSON.stringify(r.body) + JSON.stringify(logs)); }

  // ── the photos: one from each room before a second, never a file of another kind ──
  const doc = (n, room, o) => Object.assign({ id: n, path: 'p' + n, bucket: 'property-files', room, mime_type: 'image/jpeg', created_at: '2026-12-' + String(n).padStart(2, '0') }, o);
  expect(I.pickPhotos([doc(1, 'Kitchen'), doc(2, 'Kitchen'), doc(3, 'Garage'), doc(4, 'Garage', { archived_at: 'x' }), doc(5, 'Lounge', { mime_type: 'application/pdf' }), doc(6, 'Lounge', { bucket: 'private' }), doc(7, 'Bath', { source: 'relab' })]).map(z => z.id).join() === '3,2,1' && I.pickPhotos(Array.from({ length: 20 }, (_, i) => doc(i + 1, 'r' + i))).length === 6, 'photos picked');
  // what is gathered: Tim's own token for all of it, the service role only for the pictures and the Sales library's reader
  { const asked = []; const mk = who => { const T = (t, rows) => { const c = { _t: t }; ['select', 'eq', 'neq', 'in', 'gte', 'order', 'limit'].forEach(m => { c[m] = (...a) => { asked.push([who, t, m, ...a]); return c; }; }); c.then = (ok, no) => Promise.resolve({ data: rows, error: null }).then(ok, no); return c; };
      return { from: t => T(t, t === 'property_documents' ? [doc(1, 'Garage', { size_bytes: 3 }), doc(2, 'Hall', { size_bytes: 9e6 })] : t === 'property_people' ? base().people : []), rpc: (n, a) => { asked.push([who, 'rpc', n, a]); return n === 'sales_library_read' ? T(n, [{ suburb: 'Rbvale', price: 1 }]) : Promise.resolve({ data: n === 'agent_buyers_get' ? base().plan : { facts: [] }, error: null }); },
        storage: { from: () => ({ download: async p => { asked.push([who, 'download', p]); return { data: { arrayBuffer: async () => new Uint8Array([65, 66, 67]).buffer }, error: null }; } }) } }; };
    const g = await I.buyerPlanInputs(mk('tim'), mk('svc'), PID, 'buyers', true);
    expect(g.photos.length === 1 && g.photos[0].data === 'QUJD' && g.suburb === 'Rbvale' && g.sales.length === 1, 'gathered: a picture too big is left out: ' + JSON.stringify([g.photos, g.suburb]));
    expect(asked.filter(a => a[0] === 'svc').every(a => a[1] === 'download' || a[1] === 'sales_library_read' || a[2] === 'sales_library_read') && asked.some(a => a[1] === 'qa_answers' && a[2] === 'neq' && a[4] === 'client_heart'), 'everything else is read as Tim, the client heart left out of the query itself');
    asked.length = 0; const g2 = await I.buyerPlanInputs(mk('tim'), mk('svc'), PID, 'summary', false); expect(!g2.photos.length && !asked.some(a => a[0] === 'svc'), 'the summary reads no pictures and no sales'); }

  // ── the advertisement: the plan when there is one, and the very request it always was when there isn't ──
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'bd-old-')), oldF = path.join(dir, 'prefill_shared.ts'); fs.writeFileSync(oldF, execFileSync('git', ['show', 'cb072b7:fn/prefill_shared.ts'], { cwd: path.join(__dirname, '..', '..'), maxBuffer: 1e8 }));
  const OLD = await import(oldF);
  const ad = by => ({ appraisal: { setup: { v: 1, suburb: 'Rbvale', buyers: by } }, answers: [{ question_key: 'ib_hobbies', value: 'Gardening' }, { question_key: 'reason_selling', value: 'x' }], questions: [], visitNotes: ['n'], facts: base().facts, rooms: base().rooms, comps: [] });
  for (const by of [{ text: 'Buyers who love a garden.', tags: ['Gardeners'], ticked: true }, { text: 'x', ticked: false }, undefined]) for (const part of ['ad', 'heard', 'buyers']) for (const plan of [undefined, null]) {
    const z = ad(by); if (plan === null) z.plan = null; const a = S.draftInputs(part, z, ['pType', 'pLand']), b = OLD.draftInputs(part, ad(by), ['pType', 'pLand']);
    expect(JSON.stringify(a) === JSON.stringify(b) && JSON.stringify(S.buildDraftRequest(part, a.data)) === JSON.stringify(OLD.buildDraftRequest(part, b.data)), 'without a plan the request is as it was: ' + part); }
  const pl = base().plan; pl.plan.headline = 'To build it all at home'; const forAd = P.planForAd(pl, base()), z = ad({ text: 'Old words', ticked: true }); z.plan = forAd;
  const na = S.draftInputs('ad', z, ['pType']), nr = S.buildDraftRequest('ad', na.data); out.ad = na.data;
  expect(na.data.buyer_plan.headline_angle === 'To build it all at home' && na.data.buyer_plan.buyers.map(b => b.name).join() === 'Someone like you,The hands-on maker' && na.data.buyer_plan.buyers[1].uses[0].space === 'Garage' && !na.data.ideal_buyers && !na.data.ideal_buyers_brainstorm, 'with a plan: the chosen buyers, uses and headline, in place of the old');
  expect(!NEVER.test(JSON.stringify(na.data)) && /buyer_plan is what Tim and the sellers worked out/.test(nr.system) && /never say who the home is for/.test(nr.system), 'nothing private in it, and the rule on who a home suits said again: ' + (JSON.stringify(na.data).match(NEVER) || [''])[0]);
  expect(P.planForAd({ plan: { vision: 'x' }, buyers: [] }, {}) === null && P.planForAd(null, {}) === null, 'no chosen buyer: the old inputs');
  // the deployed entry: agent only, before anything, and each mode goes to its own handler
  const dp = fs.readFileSync(path.join(FN, 'doc_prefill.ts'), 'utf8'); expect(dp.indexOf('is_agent') < dp.indexOf('body.mode === "buyer_plan"') && /planForAd\(bd\.data/.test(dp), 'wired in after the agent check');
  expect(BUYD.MAX === 5, 'the rules come from the page\'s own file');
  fs.rmSync(dir, { recursive: true, force: true });
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => console.log(JSON.stringify({ errs: ['crashed: ' + e.stack] })));
