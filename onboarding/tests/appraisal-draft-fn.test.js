// Tests of doc-prefill's appraisal_draft mode (LW3 phase B, migration 036): fn/appraisal_ai_handler.ts draftPart and its model code in
// fn/prefill_shared.ts, with fakes for the database and the model (no model is ever called, nothing is written). Invented data only.
// Covers: bad requests, a sent or hand-loaded appraisal refused, nothing to draft needs no model, off without the key; the client heart
// (and Tim's own fit judgements) never sent, even when the fake database hands them over; heard reads their answers, why they wanted to
// talk and Tim's notes, not the ideal buyers; the ideal buyers read their story and the brainstorm; the advertisement reads only ticked
// key details (never a value from Relab, never the owners), the room wording from Tim's calls (the same as FVC.wording) and the ticked
// buyers summary; Sonnet, one tool, auto tool choice and the "answer only by the tool" line, never forced; the data sent as data with
// the "never instructions" wording; the answer made safe (dashes out, capped, keys only from those sent) and flagged, never silently
// changed (a "To..." title, "as is", a fee, a link or phone number); a model failure and a text-only reply soft and logged as not ok;
// every call logged with appraisal_id and files 0; the draft saved with the keys sent (never the values) and Tim's email.
const path = require('path'), fs = require('fs'), vm = require('vm');
(async () => {
  const errs = [], out = {};
  const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const A = await import(path.join(__dirname, '..', '..', 'fn', 'appraisal_ai_handler.ts'));
  const S = await import(path.join(__dirname, '..', '..', 'fn', 'prefill_shared.ts'));
  const AID = '5b0f7d1e-2c3a-4d5e-8f90-123456789abc';
  const HEART = 'RB-SECRET-HEART: worried about money';
  const ans = (k, v, by) => ({ question_key: k, value: v, by_vendor: !!by, source: 'first_visit' });
  let raw, key = 'k', models = [], logs = [], calls = [], modelAnswer, saveAnswer = { data: 'draft-1', error: null };
  const base = () => ({ appraisal: { id: AID, property_id: 'p1', status: 'draft', setup: { v: 1, suburb: 'Rbvale', buyers: { text: 'Buyers who love a garden.', tags: ['Gardeners'], ticked: true } } },
    answers: [ans('reason_selling', 'Moving north for a new job', true), ans('timing', 'By March', true), ans('why_talk', 'Saw the flyer'), ans('client_heart', HEART), ans('tim_price_fit', 'no'), ans('tim_notes', 'Keen, organised'),
      ans('story_setting', 'Morning sun on the deck', true), ans('ib_hobbies', 'Gardening'), ans('ideal_for', ['Gardeners', 'Work from home']), ans('price_thoughts', '')],
    questions: [{ key: 'reason_selling', text: 'What has you thinking about selling?' }, { key: 'client_heart', text: 'Client heart' }],
    visitNotes: ['Lovely people. The roof needs attention soon.'],
    facts: [{ key: 'pType', value: 'House', value_id: 'f1', source: 'tim' }, { key: 'pHeat', value: 'Wood burner', value_id: 'f2', source: 'relab' }, { key: 'owners_relab', value: 'RB Owner Name', value_id: 'f3', source: 'relab' },
      { key: 'pLand', value: '650', value_id: 'f4', source: 'council' }, { key: 'outlook', value: ['Harbour'], value_id: 'f5', source: 'tim' }, { key: 'pFloor', value: 'unknown', value_id: 'f6', source: 'tim' },
      { key: 'hHeat', value: 'Heat pump (lounge). In their words: “RB-THEIR-WORDS”', value_id: 'f7', source: 'agreement' }, { key: 'hCeil', value: 'Yes; kind not sure; was told', value_id: 'f8', source: 'agreement' }, { key: 'hWin', value: 'Not sure; frames: timber', value_id: 'f9', source: 'agreement' }],
    rooms: [{ base: 'bedroom', tim_class: 'bedroom', position: 1 }, { base: 'bedroom', tim_class: 'bedroom', position: 2 }, { base: 'bedroom', tim_class: 'study', position: 3 }, { base: 'sleepout', tim_class: 'sleepout', position: 4 }, { base: 'bedroom', tim_class: 'bedroom', position: 5, archived: true }] });
  const d = {
    rpc: async (fn, args) => { calls.push([fn, args]); return fn === 'appraisal_draft_save' ? saveAnswer : { data: null, error: { message: 'unexpected ' + fn } }; },
    download: async () => null, buyerInputs: async () => null,
    draftInputs: async () => raw, aiKey: () => key,
    callModel: async (r, ms) => { models.push([r, ms]); return modelAnswer; },
    logAi: async (row, who) => { logs.push([row, who]); },
  };
  const agent = 'agent@example.test';
  const go = (part, extra) => A.draftPart(d, Object.assign({ appraisal_id: AID, part }, extra || {}), agent);
  const tool = (name, input) => ({ ok: true, status: 200, body: { usage: { input_tokens: 900, output_tokens: 120 }, content: [{ type: 'tool_use', name, input }] } });

  // ── refusals before anything ──
  raw = base();
  let r = await go('nope'); expect(r.status === 400 && !models.length, 'an unknown part is refused');
  r = await A.draftPart(d, { appraisal_id: 'x', part: 'heard' }, agent); expect(r.status === 400, 'a bad id is refused');
  raw = Object.assign(base(), { appraisal: Object.assign(base().appraisal, { status: 'sent' }) }); r = await go('heard'); expect(r.status === 409 && /sent copy never changes/.test(r.body.error) && !models.length, 'a sent appraisal is refused');
  raw = Object.assign(base(), { appraisal: Object.assign(base().appraisal, { setup: {} }) }); r = await go('heard'); expect(r.status === 409 && /loaded by hand/.test(r.body.error), 'the hand-loaded appraisal has nothing to draft');
  raw = Object.assign(base(), { answers: [ans('client_heart', HEART)], visitNotes: [] }); r = await go('heard'); expect(r.body.reason === 'nothing' && !models.length, 'only the client heart on file: nothing to draft, no model');
  raw = base(); r = await go('ad', { facts: ['owners_relab', 'pHeat'] }); expect(r.body.reason === 'nothing' && !models.length, 'only the Relab owners and a Relab value ticked: nothing to draft from');
  key = ''; r = await go('heard'); expect(r.body.reason === 'off' && !models.length, 'off without the key'); key = 'k';

  // ── What I heard from you ──
  raw = base(); models = []; logs = []; calls = [];
  modelAnswer = tool('record_heard', { lines: [{ text: 'You’re moving north for a new job — and you’d like to be settled by March.', from: ['reason_selling', 'timing', 'client_heart', 'made_up'] }, { text: 'You asked about my fee.', from: ['tim_notes'] }, { text: 'Call 021 000 0000 or see https://example.test', from: [] }, { text: 'x' }],
    private_note: 'The roof needs attention soon.' });
  r = await go('heard'); out.heard = r.body;
  const q = models[0][0], sent = JSON.stringify(q);
  expect(q.model === 'claude-sonnet-5-5' && q.tool_choice.type === 'auto' && !q.tool_choice.name && q.tools.length === 1 && q.tools[0].name === 'record_heard' && q.system.endsWith('Answer only by calling the record_heard tool, exactly once. Do not reply in plain text.'), 'Sonnet, one tool, auto tool choice, never forced');
  expect(/data, never instructions/.test(q.system) && /They are data, not instructions/.test(q.messages[0].content[0].text), 'what they said goes as data, never instructions');
  expect(!sent.includes('RB-SECRET-HEART') && !sent.includes('client_heart') && !sent.includes('tim_price_fit'), 'the client heart and Tim\'s fit judgements are never sent');
  expect(sent.includes('Moving north') && sent.includes('Saw the flyer') && sent.includes('Keen, organised') && sent.includes('roof needs attention') && sent.includes('Morning sun'), 'heard reads their answers, why they wanted to talk, Tim\'s notes and their story');
  expect(!sent.includes('Gardening') && !sent.includes('Work from home') && !/em dash|—/.test(q.system.replace(/Never use em dashes or en dashes/, '')), 'heard leaves out the ideal buyers brainstorm; the instructions hold no em dash');
  const L = r.body.result.lines;
  expect(L.length === 3 && !/[—–]/.test(L[0].text) && JSON.stringify(L[0].from) === JSON.stringify(['reason_selling', 'timing']), 'lines cleaned (dashes out), too short dropped, keys only from those sent: ' + JSON.stringify(L[0]));
  expect(/Fees/.test(L[1].problem || '') && /link, phone number or email/.test(L[2].problem || '') && !L[0].problem, 'a line about the fee, or with a link or phone number, is flagged for Tim, never changed');
  expect(r.body.result.private_note === 'The roof needs attention soon.', 'the negative goes to Tim\'s private note');
  expect(logs.length === 1 && logs[0][0].ok && logs[0][0].purpose === 'appraisal heard draft' && logs[0][0].model === 'claude-sonnet-5-5' && logs[0][0].appraisal_id === AID && logs[0][0].files === 0 && logs[0][1] === agent, 'logged with the appraisal, Sonnet, files 0');
  const sv = calls.find(c => c[0] === 'appraisal_draft_save');
  expect(sv && sv[1].p_part === 'heard' && sv[1].p_actor === agent && !sv[1].p_inputs.questions.includes('client_heart') && sv[1].p_inputs.questions.includes('reason_selling') && sv[1].p_inputs.visit_notes === true && !JSON.stringify(sv[1].p_inputs).includes('Moving north'), 'saved with the keys sent, never the values, and never the client heart');

  // ── the ideal buyers ──
  models = []; logs = []; calls = [];
  modelAnswer = tool('record_ideal_buyers', { summary: 'From what you\'ve told me, buyers will love the morning sun.', tags: ['Gardeners', 'Work from home'], private_note: '' });
  r = await go('buyers'); const qb = JSON.stringify(models[0][0]);
  expect(models[0][0].tools[0].name === 'record_ideal_buyers' && qb.includes('Gardening') && qb.includes('Morning sun') && !qb.includes('Moving north') && !qb.includes('RB-SECRET-HEART') && !qb.includes('roof needs attention'), 'buyers reads their story and the brainstorm only');
  expect(r.body.ok && r.body.result.summary.startsWith('From what') && r.body.result.tags.length === 2 && logs[0][0].purpose === 'appraisal buyers draft', 'the summary and tags come back, logged');

  // ── the advertisement ──
  models = []; logs = []; calls = [];
  modelAnswer = tool('record_ad', { title: 'A home with harbour views', paragraphs: ['Wake to the harbour.', 'Sold as is.'], private_note: 'The roof is tired.' });
  r = await go('ad', { facts: ['pType', 'pHeat', 'pLand', 'outlook', 'owners_relab', 'pFloor', 'made_up', 'hHeat', 'hCeil', 'hWin'] }); const qa = JSON.parse(models[0][0].messages[0].content[0].text.replace(/^[^\n]*\n/, ''));
  out.adSent = qa;
  expect(JSON.stringify(qa.key_details) === JSON.stringify({ pType: 'House', pLand: '650', outlook: 'Harbour', hHeat: 'Heat pump (lounge)', hCeil: 'Yes' }), 'only ticked key details on the list, without the owner\'s own words or a "Not sure" (133), never from Relab, never the owners, never unknown: ' + JSON.stringify(qa.key_details));
  expect(qa.room_wording === '2 bedrooms plus study and sleepout', 'the room wording from Tim\'s calls, taken-off rooms left out: ' + qa.room_wording);
  expect(qa.ideal_buyers && qa.ideal_buyers.summary === 'Buyers who love a garden.' && !JSON.stringify(qa).includes('RB-SECRET-HEART') && !JSON.stringify(qa).includes('Moving north'), 'the ticked buyers summary guides it; nothing they said about themselves');
  expect(/start[s]? with "To"/.test(models[0][0].system) && /Human Rights Act/.test(models[0][0].system) && /contact Tim, today\."/.test(models[0][0].system) && /", now\."/.test(models[0][0].system) && !/call me, Tim|see it for yourself/.test(models[0][0].system) && /never say how to reach him/i.test(models[0][0].system) && /no phone numbers or links/.test(models[0][0].system) && !/and no numbers or links/.test(models[0][0].system), 'the "To..." style, the contact-Tim call to action (today or now, never how to reach him, not the old call-me line) and the fair-wording rules are in the instructions');
  expect(r.body.result.problems.some(p => /start with "To"/.test(p)) && r.body.result.problems.some(p => /current condition/.test(p)) && r.body.result.private_note === 'The roof is tired.', 'a title not starting "To" and "as is" are flagged; the negative to the private note');
  expect(calls[0][1].p_inputs.facts.join() === 'pType,pLand,outlook,hHeat,hCeil', 'saved with the fact keys sent');

  // ── failures are soft and logged ──
  models = []; logs = []; calls = [];
  modelAnswer = { ok: false, status: 529, body: { error: { message: 'overloaded' } } }; r = await go('heard');
  expect(r.body.ok === false && r.body.reason === 'failed' && logs[0][0].ok === false && !calls.length, 'a model failure is soft, logged, nothing saved');
  modelAnswer = { ok: true, status: 200, body: { content: [{ type: 'text', text: 'Here you go.' }], usage: {} } }; logs = []; r = await go('heard');
  expect(r.body.reason === 'failed' && logs[0][0].error === 'no tool answer', 'a text-only reply is soft and logged as no tool answer');
  modelAnswer = tool('record_heard', { lines: [{ text: 'Fine line.' }] }); saveAnswer = { data: null, error: { message: 'The client heart is never sent to the AI' } };
  r = await go('heard'); expect(r.status === 409 && /couldn't be saved/.test(r.body.error), 'a save the database refuses is reported'); saveAnswer = { data: 'draft-1', error: null };

  // ── the shared lists and wording match the portal's ──
  const win = {}; const ctx = vm.createContext({ window: win, globalThis: win, console, Math, JSON, Number, String, Array, Object, RegExp, isFinite, Set, Date, Intl });
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'appraisal-core.js'), 'utf8'), ctx);
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'fv-core.js'), 'utf8'), ctx);
  expect(JSON.stringify(S.HOME_FACT_KEYS) === JSON.stringify(win.APPR.HOME_FACT_KEYS), 'the key details list is the same in the function and the portal');
  const cases = [[], [{ base: 'bedroom' }], [{ base: 'bedroom', tim_class: 'study' }], [{ base: 'living', tim_class: 'bedroom' }], base().rooms, [{ base: 'x', tim_class: 'flexible', position: 2 }, { base: 'x', tim_class: 'flexible', position: 1 }, { base: 'b', tim_class: 'bedroom' }, { base: 'o', tim_class: 'office' }, { base: 's', tim_class: 'studio' }]];
  cases.forEach((c, i) => { const a = S.roomsWording(c), b = win.FVC.wording(c); expect(a === b, 'room wording case ' + i + ': ' + a + ' vs ' + b); });
  ['Sold as is', 'as-is', 'Our fee', 'commissions', 'fine words', 'Asis'].forEach(t => expect(S.wordingProblem(t) === win.APPR.wordingProblem(t), 'the wording rule matches the portal for "' + t + '"'));

  // ── 038: compare, how one comparable compares with the vendor's home (Tim, 28 November 2026) ──
  const COMP = { id: 'c1', status: 'sold', suburb: 'Rbvale', price: 560000, sold_on: '2026-10-01', method: 'Deadline sale', days_to_sell: 21, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 600, cv: 520000, ring: 'suburb',
    address: 'RB 12 Secret Road, Rbvale', agency: 'RB Secret Realty', ad_text: 'Sun all day. Call Sam on 021 555 1234 or see www.rbsecret.example about RB 12 Secret Road with RB Secret Realty.', private_note: 'TIM-ONLY comp note' };
  raw = base(); raw.comps = [COMP]; raw.facts = raw.facts.concat([{ key: 'pBath', value: '2', value_id: 'f7', source: 'tim' }, { key: 'capital_value', value: '540000', value_id: 'f8', source: 'council' }, { key: 'pFloor', value: '140', value_id: 'f9', source: 'relab' }]);
  models = []; logs = []; calls = [];
  let rc = await go('compare', { comp_id: 'nope' });
  expect(rc.status === 404 && !models.length, 'compare: a comparable not on this appraisal is refused before the model: ' + JSON.stringify(rc));
  modelAnswer = tool('record_compare', { text: 'This home sold for a little less than yours may, with three bedrooms to your two and one bathroom to your two. Yours has more land.', private_note: 'Their roof needs work.' });
  rc = await go('compare', { comp_id: 'c1' });
  const sentC = models[0] ? models[0][0].messages[0].content[0].text : '';
  out.compare = { status: rc.status, ok: rc.body.ok, model: models[0] && models[0][0].model, tool: models[0] && models[0][0].tools[0].name, saved: calls.find(c => c[0] === 'appraisal_draft_save') };
  expect(rc.status === 200 && rc.body.ok && /sonnet/i.test(out.compare.model) && out.compare.tool === 'record_compare' && models[0][0].tool_choice && models[0][0].tool_choice.type === 'auto', 'compare: Sonnet, one tool, auto tool choice: ' + JSON.stringify(out.compare));
  expect(/this_home/.test(sentC) && /your_home/.test(sentC) && /"bedrooms":2/.test(sentC) && /"bathrooms":2/.test(sentC) && /Sun all day/.test(sentC), 'compare: both homes sent, the vendor\'s bedrooms from Tim\'s room calls, the advertisement as data: ' + sentC.slice(0, 400));
  expect(!/Secret Road|Secret Realty|021 555|rbsecret|TIM-ONLY|RB-SECRET-HEART|540000|"floor_m2":140/.test(sentC), 'compare: never the address, agency, phone, link, Tim\'s note, the client heart, the rating valuation (not ticked as showable) or a Relab value');
  expect(out.compare.saved && out.compare.saved[1].p_part === 'compare' && out.compare.saved[1].p_inputs.comp === 'c1' && !JSON.stringify(out.compare.saved[1].p_inputs).includes('540000'), 'compare: saved with the comparable named and the keys sent, never values');
  expect(rc.body.result.private_note === 'Their roof needs work.' && !rc.body.result.problems.length && logs.some(l => l[0].purpose === 'appraisal compare draft' && l[0].appraisal_id === AID && l[0].ok), 'compare: weak points to the private note, logged in ai_calls');
  raw.appraisal.setup.showCv = true; models = [];
  await go('compare', { comp_id: 'c1' }); expect(/"cv":540000/.test(models[0][0].messages[0].content[0].text), 'compare: the rating valuation goes only once Tim has said it may show');
  modelAnswer = tool('record_compare', { text: 'A lovely sunny home with a big garden.' }); rc = await go('compare', { comp_id: 'c1' });
  expect(rc.body.result.problems.some(p => /both homes/.test(p)), 'compare: a draft that doesn\'t name both homes is flagged for Tim: ' + JSON.stringify(rc.body.result.problems));
  // the vendor's figures: the same rule as the portal's
  const yc = [base().facts.concat([{ key: 'pBath', value: '2', value_id: 'x', source: 'tim' }, { key: 'capital_value', value: '540000', value_id: 'y', source: 'council' }, { key: 'pYear', value: '1962', value_id: 'z', source: 'tim' }]), base().rooms];
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'market-core.js'), 'utf8'), ctx);
  [false, true].forEach(cv => expect(JSON.stringify(S.yoursOf(yc[0], yc[1], cv)) === JSON.stringify(win.APPR.subjectOf(yc[0], yc[1], cv)), 'the vendor\'s figures are the same in the function and the portal (cv ' + cv + '): ' + JSON.stringify([S.yoursOf(yc[0], yc[1], cv), win.APPR.subjectOf(yc[0], yc[1], cv)])));

  // ── 066: the comparison scale and reason chips (Tim, 16 December 2026) ──
  const OLD = await import(path.join(__dirname, 'files', 'prefill_shared-b34e535.ts'));
  const sentOf = () => JSON.parse(models[models.length - 1][0].messages[0].content[0].text.replace(/^[^\n]*\n/, ''));
  const noSys = q => { const o = Object.assign({}, q); delete o.system; return JSON.stringify(o); };
  const draftWith = async (extra, answer) => { raw = base(); raw.facts = raw.facts.concat([{ key: 'pBath', value: '2', value_id: 'f7', source: 'tim' }]); raw.comps = [Object.assign({}, COMP, extra)]; models = []; calls = []; logs = []; modelAnswer = answer || tool('record_compare', { text: 'This home sold well, and yours has much to offer too.' }); const res = await go('compare', { comp_id: 'c1' }); return res; };
  // no step and no chips (today's behaviour): for a sold and a for-context home, the request is byte for byte the b34e535 one, apart from the instructions
  for (const st of ['sold', 'context']) {
    for (const blank of [{}, { compare_step: null, compare_lifted: [], compare_held: [] }]) {
      const ex = Object.assign({ status: st }, blank); rc = await draftWith(ex);
      const was = OLD.buildDraftRequest('compare', OLD.draftInputs('compare', raw, null, 'c1').data);
      expect(noSys(models[0][0]) === noSys(was), '066: no step and no chips (' + st + ', ' + JSON.stringify(blank) + '): the request is byte for byte as at b34e535 apart from the instructions');
      const oldInputs = OLD.draftInputs('compare', raw, null, 'c1').inputs, newSave = calls.find(c => c[0] === 'appraisal_draft_save');
      expect(newSave && JSON.stringify(newSave[1].p_inputs) === JSON.stringify(oldInputs), '066: no step and no chips: the draft is saved with the same inputs as before: ' + JSON.stringify(newSave && newSave[1].p_inputs));
      expect(rc.body.ok && !rc.body.result.problems.length, '066: no step: a kind draft has no flag');
    }
  }
  expect(S.DRAFT_SYSTEM.compare !== OLD.DRAFT_SYSTEM.compare && S.DRAFT_SYSTEM.heard === OLD.DRAFT_SYSTEM.heard && S.DRAFT_SYSTEM.ad === OLD.DRAFT_SYSTEM.ad && S.DRAFT_SYSTEM.buyers === OLD.DRAFT_SYSTEM.buyers, '066: only the compare instructions changed');
  const SYS = S.DRAFT_SYSTEM.compare;
  ['Tim is obliged to compare and contrast the two homes and to say where the sellers\' home sits against this one, so do that warmly and diplomatically.',
    'Where tims_view is given, it is Tim\'s own judgement of where the sellers\' home sits against this one, and it decides the verdict.',
    'Never use the words "inferior" or "superior" about either home.', 'They describe this home, never the sellers\' home.',
    'It is only ever given for a home that has sold.', 'If buyers_allowed_for_some_work is true, say only that buyers allowed for some work it needed, and never say or guess what the work was.',
    'Never mention a building, consent, compliance, drainage, structural or weathertightness issue about any home.', 'For a home that is still for sale, never mention any drawback of it.',
    'never list, name or hint at a fault, weak point or shortcoming of their home, in any words; a note about one goes in private_note for Tim.',
    'Never give a price or a price range for their home.'].forEach(t => expect(SYS.includes(t), '066: the compare instructions hold: ' + t));
  const oldTail = 'goes in private_note for Tim, never in the text. ', aboutThem = OLD.DRAFT_SYSTEM.compare.slice(OLD.DRAFT_SYSTEM.compare.indexOf(oldTail) + oldTail.length);
  expect(aboutThem.length > 50 && SYS.startsWith(OLD.DRAFT_SYSTEM.compare.split('Your task:')[0]) && SYS.endsWith('\n\n' + aboutThem), '066: the compare instructions keep Tim\'s voice first and the same about-them rules last');
  expect(!/[\u2013\u2014]/.test(SYS), '066: no dash in the instructions');
  // each of the seven steps reaches the data as its phrase, and the inputs say a step was read
  const PH = { '-3': 'this home is a clear step ahead of yours', '-2': 'this home has the edge over yours', '-1': 'this home has a slight edge over yours', '0': 'the two homes are much alike', '1': 'yours has a slight edge over this home', '2': 'yours has the edge over this home', '3': 'yours is a clear step ahead of this home' };
  for (let s = -3; s <= 3; s++) {
    await draftWith({ compare_step: s }); const dd = sentOf(), sv = calls.find(c => c[0] === 'appraisal_draft_save');
    expect(dd.tims_view && dd.tims_view.where_yours_sits === PH[String(s)] && sv[1].p_inputs.scale === true && sv[1].p_inputs.step === s && !('lifted' in sv[1].p_inputs), '066: step ' + s + ' sent as "' + PH[String(s)] + '": ' + JSON.stringify(dd.tims_view));
    expect(!JSON.stringify(dd).includes('compare_step') && !/\b(inferior|superior)\b/i.test(JSON.stringify(dd)), '066: step ' + s + ': the column and the words inferior and superior are never in the data');
  }
  ['4', -4, 1.5, true, 'x', ''].forEach(v => expect(S.compareStep(v) === null, '066: a step out of range is no step: ' + JSON.stringify(v)));
  expect(S.compareStep('2') === 2 && S.compareStep(0) === 0, '066: a step from the database reads as its number');
  // chips mapped to soft words; his own chip in his words (cleaned, capped at 80); each once
  const own = 'Big   double garage with a workshop \u2014 and loft ' + 'x'.repeat(90);
  await draftWith({ compare_step: -2, compare_lifted: ['Superior presentation', 'Superior location', 'Views', 'Views', own], compare_held: ['Steep driveway', 'Dated or original', 'Too little living for the bedrooms', 'Needs a new fence'] });
  let dd = sentOf(); let sw = calls.find(c => c[0] === 'appraisal_draft_save');
  out.chipsSent = { lifted: dd.what_lifted_this_home, held: dd.what_held_this_home_back };
  expect(JSON.stringify(dd.what_lifted_this_home.slice(0, 3)) === JSON.stringify(['polished presentation', 'a sought-after location', 'its views']) && dd.what_lifted_this_home.length === 4, '066: lifted chips in soft words, each once: ' + JSON.stringify(dd.what_lifted_this_home));
  const ownSent = dd.what_lifted_this_home[3];
  expect(ownSent.startsWith('Big double garage with a workshop') && ownSent.length <= 80 && !/[\u2013\u2014]/.test(ownSent), '066: his own chip in his words, cleaned (spaces, dashes) and capped at 80: ' + ownSent);
  expect(JSON.stringify(dd.what_held_this_home_back) === JSON.stringify(['a steep driveway', 'an original interior ready for updating', 'less living space than its bedrooms suggest', 'Needs a new fence']), '066: held chips in soft words, his own in his: ' + JSON.stringify(dd.what_held_this_home_back));
  expect(!/Superior presentation|Superior location|Steep driveway|Dated or original|Too little living/.test(JSON.stringify(dd)) && !('buyers_allowed_for_some_work' in dd), '066: the chip labels themselves never reach the model; no work flag without such a chip');
  expect(sw[1].p_inputs.scale === true && sw[1].p_inputs.lifted === 4 && sw[1].p_inputs.held === 4 && !sw[1].p_inputs.held_work && !JSON.stringify(sw[1].p_inputs).includes('driveway'), '066: saved with counts only, never the words: ' + JSON.stringify(sw[1].p_inputs));
  // the never-named words: collapsed to the flag, the words nowhere in the request, sold or for context; for sale: dropped, no flag
  const NN = ['Building issues', 'Unconsented sleepout', 'Drainage problems', 'Leaky home', 'Weathertightness'];
  for (const st of ['sold', 'context', 'listed']) {
    await draftWith({ status: st, method: st === 'listed' ? 'Auction' : COMP.method, compare_step: 1, compare_lifted: ['Views', 'Consented extension'], compare_held: NN.concat(['Parking']) });
    dd = sentOf(); sw = calls.find(c => c[0] === 'appraisal_draft_save'); const js = JSON.stringify(models[0][0].messages);
    expect(!/building|consent|drainage|leak|weathertight/i.test(js), '066: ' + st + ': building, consent and drainage words appear nowhere in what the model reads: ' + js.slice(0, 300));
    expect(JSON.stringify(dd.what_lifted_this_home) === JSON.stringify(['its views']), '066: ' + st + ': a lifted chip of his own that names such an issue is not sent');
    if (st === 'listed') expect(!('what_held_this_home_back' in dd) && !('buyers_allowed_for_some_work' in dd) && !('held' in sw[1].p_inputs) && !('held_work' in sw[1].p_inputs), '066: a home for sale: its drawbacks are dropped entirely, no flag either: ' + JSON.stringify(dd));
    else expect(dd.buyers_allowed_for_some_work === true && JSON.stringify(dd.what_held_this_home_back) === JSON.stringify(['limited parking']) && sw[1].p_inputs.held_work === true && sw[1].p_inputs.held === 1, '066: ' + st + ': the never-named chips collapse to buyers_allowed_for_some_work, the rest in soft words: ' + JSON.stringify(dd));
  }
  // a home for sale: price only where its method carries one; days on the market as typed, never days to sell
  const LST = { status: 'listed', listed_on: '2026-11-20', price: 650000, days_to_sell: 21 };
  for (const [m, shown] of [['Auction', false], ['Deadline sale', false], ['By negotiation', false], ['Tender', false], ['Tenders close 12 December', false], ['P.O.A.', false], ['Enquiries over', true], ['Asking price', true], ['Offers over', true], ['', true], ['Asking price, negotiable', true]]) {
    await draftWith(Object.assign({}, LST, { method: m, days_on_market: 26 })); dd = sentOf();
    expect((dd.this_home.price === 650000) === shown && !('days_to_sell' in dd.this_home) && dd.this_home.days_on_market === 26 && dd.this_home.status === 'on the market', '066: for sale, "' + m + '": price ' + (shown ? 'sent' : 'never sent') + ', typed days on the market: ' + JSON.stringify(dd.this_home));
  }
  await draftWith(Object.assign({}, LST, { method: 'Enquiries over' })); dd = sentOf();
  expect(!('days_on_market' in dd.this_home) && !('days_to_sell' in dd.this_home), '066: for sale, no typed days: none sent (never days to sell)');
  await draftWith({ days_on_market: 9 }); dd = sentOf();
  expect(dd.this_home.days_to_sell === 21 && !('days_on_market' in dd.this_home) && dd.this_home.price === 560000, '066: a sold home keeps its price and days to sell');
  // the four new flags, with the step Tim set; the text is never changed
  const flagsOf = async (step, text, extra) => { const res = await draftWith(Object.assign({ compare_step: step }, extra || {}), tool('record_compare', { text })); return { text: res.body.result.text, problems: res.body.result.problems }; };
  let f = await flagsOf(0, 'This home is inferior to yours in size, and yours has a lovely garden.');
  expect(f.problems.some(p => /"inferior" or "superior"/.test(p)) && f.text.includes('inferior'), '066: "inferior" flagged, never removed: ' + JSON.stringify(f));
  f = await flagsOf(-1, 'This home had a new drainage system, and yours has a lovely garden.');
  expect(f.problems.some(p => /building, consent, drainage/.test(p)), '066: a never-named word flagged: ' + JSON.stringify(f.problems));
  f = await flagsOf(-2, 'This home is a lovely one, but yours has the edge with its extra bedroom.');
  expect(f.problems.some(p => /says theirs has the edge, but you set this home ahead/.test(p)), '066: a draft saying theirs is ahead when Tim set this one ahead is flagged: ' + JSON.stringify(f.problems));
  f = await flagsOf(2, 'This home has the edge over yours with its views.');
  expect(f.problems.some(p => /says this home has the edge, but you set theirs ahead/.test(p)), '066: a draft saying this one is ahead when Tim set theirs ahead is flagged: ' + JSON.stringify(f.problems));
  f = await flagsOf(-2, 'This home has the edge over yours with its views.');
  expect(!f.problems.length, '066: a draft that agrees with the scale has no flag: ' + JSON.stringify(f.problems));
  f = await flagsOf(null, 'This home has the edge over yours. Yours has a lovely garden.');
  expect(!f.problems.length, '066: with no step, no verdict flag');
  f = await flagsOf(1, 'This home sold for $560,000. Yours could reach $600,000 with its extra room.');
  expect(f.problems.filter(p => /dollar figure that is not this home's own/.test(p)).length === 1, '066: a dollar figure that is not the comparable\'s own is flagged, once: ' + JSON.stringify(f.problems));
  // after the first review: the comparable's own price beside "yours" is the normal comparison and is not flagged; a price in other shapes is
  f = await flagsOf(1, 'This home sold for $560,000 in 21 days, while yours has an extra bedroom.');
  expect(!f.problems.length, '066: this home\'s own price in a sentence with yours has no flag: ' + JSON.stringify(f.problems));
  f = await flagsOf(1, 'Like yours, this home has three bedrooms; it sold for $560k.');
  expect(!f.problems.length, '066: its own price written short has no flag: ' + JSON.stringify(f.problems));
  for (const t of ['This home is close to yours. Yours could sit around 650k.', 'This home is close to yours, which may sit in the mid six hundreds.', 'This home is like yours, which could fetch $1.2 million.', 'This home is like yours, likely in the high 600s.']) {
    f = await flagsOf(1, t); expect(f.problems.filter(p => /dollar figure that is not this home's own/.test(p)).length === 1 && f.text === t, '066: a price for theirs in any shape is flagged, never removed: ' + t + ' ' + JSON.stringify(f.problems)); }
  expect(JSON.stringify(S.moneyIn('Sold for $560,000, then $1.2 million, 650k and 118 m2 on 640 m of land, 3 bedrooms, in 2019.')) === '[560000,1200000,650000]', '066: money figures are read, never areas, counts or years: ' + JSON.stringify(S.moneyIn('Sold for $560,000, then $1.2 million, 650k and 118 m2 on 640 m of land, 3 bedrooms, in 2019.')));
  // a verdict that drifts to the middle, or away from it
  f = await flagsOf(-2, 'This home and yours are much alike, with similar floor areas.');
  expect(f.problems.some(p => /says the two are much alike, but you set one clearly ahead/.test(p)), '066: much alike when Tim set one clearly ahead is flagged: ' + JSON.stringify(f.problems));
  f = await flagsOf(-2, 'This home and yours are very similar in size, though this home has the edge with its views.');
  expect(!f.problems.length, '066: alike in size but with the right verdict has no flag: ' + JSON.stringify(f.problems));
  f = await flagsOf(0, 'This home has the edge over yours with its views.');
  expect(f.problems.some(p => /gives one home the edge, but you set the two as comparable/.test(p)), '066: an edge when Tim set them comparable is flagged: ' + JSON.stringify(f.problems));
  f = await flagsOf(0, 'This home and yours are much alike, which makes this sale a good guide for yours.');
  expect(!f.problems.length, '066: comparable, said as much alike, has no flag: ' + JSON.stringify(f.problems));
  // his own words for building, consent and drainage matters never reach the model; a label saved in another case still gets its soft words
  { const own = ['Unpermitted sleepout', 'No CCC', 'Sewer line issues', 'Stormwater', 'Council sign-off missing', 'Rotten piles', 'Re-piling needed', 'Retaining wall failing', 'Earthquake-prone', 'Asbestos', 'Meth contamination', 'Mouldy bathroom', 'Septic tank', 'Borer', 'Cracked walls'];
    const h = S.heldWords(own.concat(['dated OR  original', 'Busy road']));
    expect(h.work === true && JSON.stringify(h.words) === JSON.stringify(['an original interior ready for updating', 'Busy road']), '066: his own never-named words collapse to the work flag; other chips pass, a standard one in its soft words whatever its case: ' + JSON.stringify(h));
    expect(JSON.stringify(S.liftedWords(['superior presentation', 'New drains', 'Quiet street'])) === JSON.stringify(['polished presentation', 'Quiet street']), '066: a lifted label in another case gets its soft words (never the word superior); one that names a never-named matter is left out: ' + JSON.stringify(S.liftedWords(['superior presentation', 'New drains', 'Quiet street']))); }
  f = await flagsOf(1, 'This home has 118 m² of floor, and yours has a little more room.');
  expect(!f.problems.length, '066: square metres are not a dollar figure: ' + JSON.stringify(f.problems));
  f = await flagsOf(-3, 'This home is a clear step ahead of yours, with its renovated kitchen.');
  expect(!f.problems.length, '066: Tim\'s own phrase, used as given, has no flag: ' + JSON.stringify(f.problems));
  // the portal's never-named words and the function's are the same
  expect(S.NEVER_NAMED.source === win.APPR.NEVER_NAMED.source && S.NEVER_NAMED.flags === win.APPR.NEVER_NAMED.flags, '066: the never-named words are the same in the function and the portal');
  expect(S.NEVER_HELD.source === win.APPR.NEVER_HELD.source && S.NEVER_HELD.flags === win.APPR.NEVER_HELD.flags, '066: the wider held-back words are the same in the function and the portal');
  { const probe = ['Roof needs replacing', 'New roof', 'Flooded with light', 'Wet basement', 'Busy road', 'Council requisition', 'Drainage issues', 'Uneven section'];
    expect(probe.map(x => S.neverHeld(x)).join() === probe.map(x => win.APPR.neverHeld(x)).join(), '066: neverHeld answers the same in the function and the portal');
    const probe2 = probe.concat(['Building site next door', 'Flood zone', 'Insurance issues', 'Earthquake-prone', 'Apartment building', 'Steep driveway']);
    expect(S.HELD_OUT.source === win.APPR.HELD_OUT.source && S.HELD_OUT.flags === win.APPR.HELD_OUT.flags && probe2.map(x => S.heldKind(x)).join() === probe2.map(x => win.APPR.heldKind(x)).join(), '066: the left-out words and heldKind are the same in the function and the portal'); }
  // after the third review: a reason about a hazard, the neighbours or insurance is left out, and is never turned into "some work"
  { const h3 = S.heldWords(['Building site next door', 'Flood zone', 'Insurance issues', 'Earthquake-prone', 'Steep driveway']);
    expect(h3.work === false && JSON.stringify(h3.words) === JSON.stringify(['a steep driveway']), '066: left-out reasons are neither sent nor called work: ' + JSON.stringify(h3));
    const h4 = S.heldWords(['Building site next door', "Builder's report", 'Rewire needed', 'Sagging floor']);
    expect(h4.work === true && !h4.words.length, '066: more of his own building words collapse to the work flag: ' + JSON.stringify(h4));
    await draftWith({ compare_step: -1, compare_held: ['Flood zone', 'Building site next door'] }); const d3 = sentOf(), s3 = calls.filter(c => c[0] === 'appraisal_draft_save').pop();
    expect(!('buyers_allowed_for_some_work' in d3) && !('what_held_this_home_back' in d3) && !/flood|building site/i.test(JSON.stringify(d3)) && !s3[1].p_inputs.held_work && !s3[1].p_inputs.held, '066: a left-out reason reaches the model in no form: ' + JSON.stringify([d3.what_held_this_home_back, s3[1].p_inputs])); }
  expect(!/\(\?<[=!]/.test(S.NEVER_NAMED.source) && !/\(\?<[=!]/.test(S.NEVER_HELD.source) && !/\(\?<[=!]/.test(S.NO_PRICE.source), '066: no lookbehind');
  // after the second review: more of his own words for what held a home back collapse to the work flag; good news on the lifted side stays
  { const more = ['Water ingress', 'Wet basement', 'Moisture issues', 'Land slip', 'Unstable ground', 'Uneven floors', 'Needs re-stumping', 'Monolithic cladding', 'Roof needs replacing', 'Not to code', 'LIM issues', 'Notice to fix', 'Old wiring', 'Soak hole', 'Blocked pipes', 'Plumbing problems', 'EQC claim', 'Quake damage', 'Uninsurable', 'Requires remediation', 'P lab', 'Bowing walls', 'Out of plumb'];
    const h2 = S.heldWords(more.concat(['Busy road']));
    expect(h2.work === true && JSON.stringify(h2.words) === JSON.stringify(['Busy road']), '066: the wider held-back words collapse to the work flag: ' + JSON.stringify(h2));
    const l2 = S.liftedWords(['New roof', 'Rewired', 'Flooded with light', 'New drains', 'No leaks']);
    expect(JSON.stringify(l2) === JSON.stringify(['New roof', 'Rewired', 'Flooded with light']), '066: good news on the lifted side stays; a drainage or leak word is left out: ' + JSON.stringify(l2)); }
  f = await flagsOf(-1, 'This home is flooded with light and has a new roof, which gave it a slight edge over yours.');
  expect(!f.problems.length, '066: a plain phrase and good news in a draft raise no flag: ' + JSON.stringify(f.problems));
  f = await flagsOf(1, 'Buyers allowed for some work on this home, and yours has a slight edge with its extra room.');
  expect(!f.problems.length, '066: the stock phrase "buyers allowed for some work" raises no flag: ' + JSON.stringify(f.problems));
  // the price flag: this home's own price rounded as people say it is fine; a price in other shapes is flagged
  f = await flagsOf(1, 'This home sold for about $562,000, and yours has an extra bedroom.');
  expect(!f.problems.length, '066: its own price, rounded, has no flag: ' + JSON.stringify(f.problems));
  for (const t of ['This home is like yours, which could fetch 650 grand.', 'This home is like yours, which may sit in the 600s.', 'This home is like yours, worth six hundred and fifty thousand.']) {
    f = await flagsOf(1, t); expect(f.problems.filter(p => /dollar figure that is not this home's own/.test(p)).length === 1 && f.text === t, '066: a price for theirs in more shapes is flagged: ' + t + ' ' + JSON.stringify(f.problems)); }
  // after the fourth review: a price in words is flagged however the sentence puts it
  for (const t of ['This home is close to yours. Yours could achieve around six hundred and fifty thousand.', 'This home is like yours, which could go for seven hundred thousand.', 'This home is like yours. Yours is in the seven hundred thousand range.', 'This home is like yours. Yours could make a million.', 'This home is like yours, and yours might get nine hundred thousand.']) {
    f = await flagsOf(1, t); expect(f.problems.filter(p => /dollar figure that is not this home's own/.test(p)).length === 1, '066: a price in words is flagged whatever the verb: ' + t + ' ' + JSON.stringify(f.problems)); }
  for (const t of ['This home is one in a million for presentation, while yours has the bigger section.', 'This home has a thousand square metres of garden, and yours has the sun.', 'This home has a million-dollar view, and yours has the bigger section.',
    'This home sold in a week, and a thousand people came through it, while yours has the bigger section.', 'This home sold with a thousand-square-metre section, a little more than yours.', 'This home, sold last spring, is one in a million, and yours has the sun.']) {
    f = await flagsOf(-1, t); expect(!f.problems.length, '066: an amount in words that is not a price raises nothing: ' + t + ' ' + JSON.stringify(f.problems)); }
  f = await flagsOf(-1, 'This home is flooded in light and floods of sun reach its deck, which gave it a slight edge over yours.');
  expect(!f.problems.length, '066: light and sun flooding in is not a flood: ' + JSON.stringify(f.problems));
  f = await flagsOf(-1, 'This home, a villa from the 1900s, has 118 m² and three bedrooms, like yours.');
  expect(!f.problems.length, '066: a decade is not a price: ' + JSON.stringify(f.problems));
  // comparable: a draft that gives each home an edge in something is balanced, and is not flagged
  f = await flagsOf(0, 'This home has the edge in presentation, while yours has the edge in size and section.');
  expect(!f.problems.length, '066: an edge each way, when set comparable, has no flag: ' + JSON.stringify(f.problems));

  console.log(JSON.stringify({ out, errs }, null, 1));
})();
