// Tests of the sales-report edge function's request handling (fn/sales_report_handler.ts), with fakes for the database functions,
// storage and email (nothing is ever sent). Covers: preflight and methods, body size, bad JSON, unknown actions; open (the network
// passed through, the header as short-lived signed links with its credit, never a path); signup (only the form's fields passed, the
// hidden field, a database refusal shown plainly and anything else hidden, the link emailed once to the address given with a link on
// our own site only, the send recorded, a failed send said plainly, never the token in the answer, spam and already-sent told it
// went with nothing sent); report and photos (tokens that aren't tokens never reach the database, photo paths signed and only ours,
// at most 24); more (only the four answers passed: address, timing, call and the market update yes; Tim emailed once at the email the database gives, the send recorded, no email
// address on the profile recorded as an error); the form's tick passed as "wants" only, never as consent; the email wording (plain, warm, no em dashes, the sign-off from Tim's profile).
const path = require('path');
(async () => {
  const errs = [], out = {};
  const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'sales_report_handler.ts'));
  const TOK = 'Zq3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX';
  const ID1 = '11111111-1111-4111-8111-111111111111', ID2 = '22222222-2222-4222-8222-222222222222', SID = '33333333-3333-4333-8333-333333333333';
  const contact = { name: 'Rb Agent', licence: 'Licensed REAA 2008 (RB)', phone: '021 000 0000', email: 'rb-agent@example.com' };
  const look = { header: { path: 'clips/rb.mp4', still: 'stills/rb.jpg', credit: 'DunedinNZ' }, review: { reviewer: 'Rb T.', rating: 5, body: 'Rb words.' }, contact };
  let calls = [], mails = [], signs = [], answer = {}, mailFail = false;
  const db = async (fn, args) => {
    calls.push([fn, args]);
    if (answer[fn]) return answer[fn];
    if (fn === 'report_public_open') return { data: { ok: true, homes: 2412, median: 640000, suburbs: { Rbvale: 3 }, groups: [], look, stamp: '1797539305950.e8baebe4a3031e63d863a6229527794b' }, error: null };
    if (fn === 'report_public_signup') return { data: { ok: true, send: true, id: SID, token: TOK, first_name: 'Robin', email: 'rb-robin@example.com', contact }, error: null };
    if (fn === 'report_public_mailed') return { data: null, error: null };
    if (fn === 'report_public_report') return args.p_token === TOK ? { data: { ok: true, first_name: 'Robin', rows: [[ID1, '1 Rb Street', 'Rbvale', '2026-12-01', 600000, 3, 120, 500, 20, 2]], groups: [], look, more: {} }, error: null } : { data: { ok: false, reason: 'closed' }, error: null };
    if (fn === 'report_public_texts') return { data: { ok: true, mobile: '029 9999 9901', checked: false, send: null }, error: null };   // (071) a call: the mobile they gave, not checked
    if (fn === 'report_public_photos') return { data: { ok: true, photos: { [ID1]: ['sales/rb/1a.jpg', 'sales/rb/1b.jpg'], [ID2]: [] } }, error: null };
    if (fn === 'report_public_more') return { data: { ok: true, more: { address: false, timing: null, call: true }, call_new: true, id: SID, lead_id: ID2, tim_email: 'rb-agent@example.com', person: { name: 'Robin Rbtest', email: 'rb-robin@example.com', mobile: '029 9999 9901', via: 'print', tag: 'flyer', mainly: 'selling', address: '', timing: 'soon', consent: true, step: true, connected: false } }, error: null };
    return { data: null, error: { message: 'unknown' } };
  };
  const h = H.makeHandler({ cors: (req) => ({ 'Access-Control-Allow-Origin': H.SITES.includes(req.headers.get('Origin') || '') ? req.headers.get('Origin') : H.SITES[0] }), rpc: db,
    sign: async (bucket, paths, secs) => { signs.push([bucket, paths, secs]); const o = {}; for (const p of paths) if (!p.includes('missing')) o[p] = 'https://rb.supabase.co/storage/v1/object/sign/' + bucket + '/' + p + '?token=t'; return o; },
    mail: async (kind, msg) => { mails.push([kind, msg]); if (mailFail) throw new Error('SMTP down'); }, signupMs: 0 });
  const post = (body, headers) => h(new Request('https://x.supabase.co/functions/v1/sales-report', { method: 'POST', headers: Object.assign({ 'Content-Type': 'application/json', 'x-forwarded-for': '6.6.6.6, 203.0.113.7', Origin: 'https://portal.dunnerstunner.co.nz' }, headers || {}), body: typeof body === 'string' ? body : JSON.stringify(body) }));

  let r = await h(new Request('https://x/f', { method: 'OPTIONS', headers: { Origin: 'https://packages.dunnerstunner.co.nz' } }));
  expect(r.status === 200 && r.headers.get('Access-Control-Allow-Origin') === 'https://packages.dunnerstunner.co.nz', 'preflight answers our own site');
  r = await h(new Request('https://x/f', { method: 'OPTIONS', headers: { Origin: 'https://evil.example.com' } }));
  expect(r.headers.get('Access-Control-Allow-Origin') !== 'https://evil.example.com', 'another site is not let in');
  r = await h(new Request('https://x/f', { method: 'GET' })); expect(r.status === 405, 'GET refused');
  r = await post('not json'); expect(r.status === 400, 'bad JSON');
  r = await post('[]'); expect(r.status === 400, 'an array');
  r = await post({ action: 'drop' }); expect(r.status === 400, 'unknown action');
  r = await post('x'.repeat(H.MAX_BODY + 1)); expect(r.status === 413, 'too big');
  expect(!calls.length, 'none of that reached the database');

  // open
  r = await post({ action: 'open' }); let j = await r.json();
  expect(j.ok === true && j.homes === 2412 && j.stamp && !('consent_words' in j), 'open: the teaser (no consent words: the question is on the report only)');
  expect(calls[0][0] === 'report_public_open' && calls[0][1].p_net === '203.0.113.7', 'open: the real network (the last X-Forwarded-For entry)');
  expect(j.look.header && /^https:\/\/rb\.supabase\.co\/storage\/v1\/object\/sign\/header-library\/clips\/rb\.mp4/.test(j.look.header.video) && /stills\/rb\.jpg/.test(j.look.header.still) && j.look.header.credit === 'DunedinNZ', 'open: the header as signed links, with its credit');
  expect(!JSON.stringify(j).includes('"clips/rb.mp4"') && signs[0][0] === 'header-library' && signs[0][2] <= 3600, 'open: never the stored path; links last an hour at most');
  answer.report_public_open = { data: { ok: true, look: { header: { path: '../../etc', still: 'x' } } }, error: null };
  r = await post({ action: 'open' }); j = await r.json(); expect(j.look.header === null, 'open: a path that is not a clip is never signed');
  answer.report_public_open = { data: { ok: false, reason: 'busy_network' }, error: null };
  r = await post({ action: 'open' }); j = await r.json(); expect(j.ok === false && j.reason === 'busy_network', 'open: busy');
  answer.report_public_open = { data: null, error: { message: 'relation x does not exist' } };
  r = await post({ action: 'open' }); j = await r.json(); expect(j.ok === false && !JSON.stringify(j).includes('relation'), 'open: an error stays hidden');
  delete answer.report_public_open;

  // signup
  calls = []; mails = [];
  const form = { action: 'signup', first_name: 'Robin', last_name: 'Rbtest', email: 'rb-robin@example.com', mobile: '029 9999 9901', mainly: 'selling', wants: true, consent: true, via: 'print', tag: 'flyer', stamp: 'st', website: '', extra: 'SHOULD NOT PASS', token: TOK };
  r = await post(form); j = await r.json();
  expect(j.ok === true && Object.keys(j).length === 1, 'signup: just ok (never the token)');
  const sc = calls.find(c => c[0] === 'report_public_signup');
  expect(sc && sc[1].p_spam === false && sc[1].p_net === '203.0.113.7' && JSON.stringify(Object.keys(sc[1].p).sort()) === JSON.stringify(['email', 'first_name', 'last_name', 'mainly', 'mobile', 'stamp', 'tag', 'via', 'wants']) && sc[1].p.wants === 'true' && sc[1].p.via === 'print', 'signup: only the form\'s fields go to the database, the tick as "wants" and never as consent');
  expect(mails.length === 1 && mails[0][0] === 'sales_report_link' && mails[0][1].to === 'rb-robin@example.com' && mails[0][1].subject === 'Your Dunedin Sales Report', 'signup: one email to the address given');
  const html = mails[0][1].html;
  expect(html.includes('href="https://portal.dunnerstunner.co.nz/sales-report/#r=' + TOK + '"'), 'signup: the link is on the site they signed up from, the token after #');
  expect(html.includes('Hi Robin,') && html.includes("If you didn't ask for this") && html.includes('Rb Agent') && html.includes('021 000 0000') && !/\u2014|\u2013/.test(html), 'signup: warm plain wording, the sign-off from the profile, no dashes');
  const mc = calls.find(c => c[0] === 'report_public_mailed');
  expect(mc && mc[1].p_id === SID && mc[1].p_kind === 'link' && mc[1].p_error === null, 'signup: the send recorded');
  mails = []; calls = [];
  r = await post(form, { Origin: 'https://evil.example.com' }); await r.json();
  expect(mails[0] && mails[0][1].html.includes('href="https://packages.dunnerstunner.co.nz/sales-report/#r='), 'signup from another site: the link is still on ours');
  mails = []; calls = []; mailFail = true;
  r = await post(form); j = await r.json(); mailFail = false;
  expect(j.ok === false && /couldn't send the email/.test(j.error) && calls.some(c => c[0] === 'report_public_mailed' && c[1].p_error === 'SMTP down'), 'signup: a failed send said plainly and recorded');
  mails = []; calls = [];
  r = await post(Object.assign({}, form, { website: 'http://spam' })); j = await r.json();
  expect(calls[0][1].p_spam === true, 'signup: the hidden field marks it');
  mails = [];
  answer.report_public_signup = { data: { ok: true, send: false, reason: 'spam' }, error: null };
  r = await post(form); j = await r.json(); expect(j.ok === true && Object.keys(j).length === 1 && !mails.length, 'signup: spam told it went, nothing sent');
  answer.report_public_signup = { data: { ok: true, send: false, reason: 'already_sent' }, error: null };
  r = await post(form); j = await r.json(); expect(j.ok === true && !mails.length, 'signup: three links today already: told it went, nothing sent');
  answer.report_public_signup = { data: null, error: { message: 'Please check your mobile number (for example 021 123 4567)' } };
  r = await post(form); j = await r.json(); expect(r.status === 400 && j.error === 'Please check your mobile number (for example 021 123 4567)', 'signup: a refusal shown plainly');
  answer.report_public_signup = { data: null, error: { message: 'duplicate key value violates unique constraint' } };
  r = await post(form); j = await r.json(); expect(j.error === 'Something went wrong. Please try again in a minute.', 'signup: anything else hidden');
  answer.report_public_signup = { data: { ok: false, reason: 'busy_network' }, error: null };
  r = await post(form); j = await r.json(); expect(j.ok === false && j.reason === 'busy_network' && !mails.length, 'signup: busy');
  delete answer.report_public_signup;

  // report
  calls = [];
  for (const t of ['', 'short', TOK + '!', "x' or 1=1 --" + 'a'.repeat(31), 123, null]) { r = await post({ action: 'report', token: t }); j = await r.json(); expect(j.ok === false && j.reason === 'closed', 'not a token: closed ' + t); }
  expect(!calls.length, 'tokens that aren\'t tokens never reach the database');
  r = await post({ action: 'report', token: TOK }); j = await r.json();
  expect(j.ok === true && j.rows.length === 1 && j.first_name === 'Robin' && j.look.header.video.includes('sign/header-library'), 'report: the rows and the signed header');
  r = await post({ action: 'report', token: TOK.replace('Z', 'Y') }); j = await r.json(); expect(j.ok === false && j.reason === 'closed', 'report: a link that isn\'t live');

  // photos
  calls = []; signs = [];
  r = await post({ action: 'photos', token: TOK, ids: [ID1, ID2, 'not-an-id', 5], suburb: 'saint-clair' }); j = await r.json();
  const pc = calls.find(c => c[0] === 'report_public_photos');
  expect(pc && JSON.stringify(pc[1].p_ids) === JSON.stringify([ID1, ID2]) && pc[1].p_suburb === 'saint-clair', 'photos: only ids passed');
  expect(j.ok === true && j.photos[ID1].length === 2 && j.photos[ID1][0].includes('sign/sales-library/sales/rb/1a.jpg') && j.photos[ID2].length === 0, 'photos: signed links in order');
  expect(signs[0][0] === 'sales-library' && signs[0][2] <= 3600, 'photos: the sales library, an hour at most');
  answer.report_public_photos = { data: { ok: true, photos: { [ID1]: ['sales/rb/1a.jpg', 'other/x.jpg', 'sales/missing.jpg'] } }, error: null };
  signs = []; r = await post({ action: 'photos', token: TOK, ids: [ID1] }); j = await r.json();
  expect(j.photos[ID1].length === 1 && !signs[0][1].includes('other/x.jpg'), 'photos: only the sales folder is ever signed; one that will not sign is left out');
  delete answer.report_public_photos;
  calls = [];
  r = await post({ action: 'photos', token: TOK, ids: Array.from({ length: 25 }, () => ID1) }); j = await r.json();
  expect(j.ok === false && j.reason === 'too_many' && !calls.length, 'photos: more than 24 refused before the database');

  // more
  calls = []; mails = [];
  r = await post({ action: 'more', token: TOK, consent: 'true' }); await r.json();
  expect(!('consent' in (calls.find(c => c[0] === 'report_public_more') || [0, { p: {} }])[1].p), 'more: a yes that is not exactly true is not passed');
  calls = []; mails = [];
  r = await post({ action: 'more', token: TOK, call: true, address: '12 Rb Street', timing: 'soon', extra: 'x', consent: true }); j = await r.json();
  const mo = calls.find(c => c[0] === 'report_public_more');
  expect(mo && JSON.stringify(mo[1].p) === JSON.stringify({ address: '12 Rb Street', timing: 'soon', call: 'true', consent: 'true' }), 'more: only the four answers passed (the market update yes with their token)');
  expect(j.ok === true && j.more.call === true && !('tim_email' in j) && !('person' in j), 'more: the answer has nothing of Tim\'s or theirs');
  expect(mails.length === 1 && mails[0][0] === 'sales_report_call' && mails[0][1].to === 'rb-agent@example.com' && mails[0][1].subject === 'Sales report: Robin Rbtest asked you to call', 'more: Tim emailed once, at his profile email');
  const ch = mails[0][1].html;
  expect(ch.includes('tel:02999999901') && ch.includes('the printed QR code (flyer)') && ch.includes('Mainly selling') && ch.includes('In the next 6 months') && ch.includes('Said yes on their report') && ch.includes('Needs you') && !/\u2014|\u2013/.test(ch), 'more: Tim\'s email says who, how to reach them and where they came in');
  expect(calls.some(c => c[0] === 'report_public_mailed' && c[1].p_kind === 'call' && c[1].p_error === null), 'more: the call email recorded');
  calls = []; mails = [];
  answer.report_public_more = { data: { ok: true, more: { call: true } }, error: null };
  r = await post({ action: 'more', token: TOK, call: true }); j = await r.json(); expect(j.ok === true && !mails.length, 'more: asked again: no second email');
  answer.report_public_more = { data: { ok: true, more: { call: true }, call_new: true, id: SID, tim_email: null, person: {} }, error: null };
  calls = []; r = await post({ action: 'more', token: TOK, call: true }); j = await r.json();
  expect(j.ok === true && !mails.length && calls.some(c => c[0] === 'report_public_mailed' && /No email address/.test(c[1].p_error)), 'more: no email on the profile: recorded, nothing sent');
  answer.report_public_more = { data: null, error: { message: 'Please add your street address, for example 12 Sample Street, Mornington' } };
  r = await post({ action: 'more', token: TOK, address: 'x' }); j = await r.json(); expect(j.error && j.error.startsWith('Please add your street address'), 'more: a refusal shown plainly');
  delete answer.report_public_more;
  // (seventh review) "busy" from the database (the rows of Tim's records were in use for about 2 seconds): passed on as "busy", never
  // as a dead link, and no email to Tim
  mails = []; answer.report_public_more = { data: { ok: false, reason: 'busy' }, error: null };
  r = await post({ action: 'more', token: TOK, call: true }); j = await r.json(); expect(j.ok === false && j.reason === 'busy' && !mails.length, 'more: busy is passed on as busy, nothing emailed');
  answer.report_public_report = { data: { ok: false, reason: 'busy' }, error: null };
  r = await post({ action: 'report', token: TOK }); j = await r.json(); expect(j.ok === false && j.reason === 'busy', 'report: busy is passed on as busy (the page keeps the link)');
  delete answer.report_public_report;

  // review fixes: an IPv6 caller is counted by its /64; IPv4 as it is; offer-public's own reading unchanged
  const C = H.cutNet;
  expect(C('2001:db8:aaaa:bbbb:1:2:3:4') === '2001:db8:aaaa:bbbb::/64' && C('2001:0db8:aaaa:bbbb:ffff:ffff:ffff:ffff') === '2001:db8:aaaa:bbbb::/64', 'IPv6: cut to its /64, leading zeros dropped');
  expect(C('2001:db8::1') === '2001:db8:0:0::/64' && C('2001:db8:1:2::') === '2001:db8:1:2::/64' && C('::1') === '0:0:0:0::/64' && C('[2001:db8:1:2::9]') === '2001:db8:1:2::/64' && C('fe80::1%eth0') === 'fe80:0:0:0::/64', 'IPv6: short forms, brackets and a zone');
  expect(C('::ffff:203.0.113.7') === '203.0.113.7' && C('0:0:0:0:0:ffff:203.0.113.7') === '203.0.113.7' && C('64:ff9b::203.0.113.7') === '64:ff9b:0:0::/64', 'IPv6: an IPv4 address written as IPv6 is the IPv4 one');
  expect(C('203.0.113.7') === '203.0.113.7' && C('unknown') === 'unknown' && C('1:2:3') === '1:2:3' && C('1::2::3') === '1::2::3' && C('2001:db8:zz::1') === '2001:db8:zz::1', 'IPv4, unknown and nonsense: kept as they are');
  calls = [];
  await post({ action: 'open' }, { 'cf-connecting-ip': '2001:db8:aaaa:bbbb:1234:5678:9abc:def0' });
  await post({ action: 'open' }, { 'cf-connecting-ip': '2001:db8:aaaa:bbbb:ffff::1' });
  expect(calls.length === 2 && calls.every(c => c[1].p_net === '2001:db8:aaaa:bbbb::/64'), 'two addresses in one /64 are one network to the limits: ' + calls.map(c => c[1].p_net).join(' '));
  const OP = await import(path.join(__dirname, '..', '..', 'fn', 'offer_public_handler.ts'));
  expect(OP.netOf(new Request('https://x', { headers: { 'cf-connecting-ip': '2001:db8:aaaa:bbbb:1::1' } })) === '2001:db8:aaaa:bbbb:1::1', 'offer-public still reads the whole address');
  // the site's cap: Tim emailed the first time in a day (the database says when), the person told it is busy
  calls = []; mails = [];
  answer.report_public_signup = { data: { ok: false, reason: 'busy_site', tell_tim: true, tim_email: 'rb-agent@example.com' }, error: null };
  r = await post(form); j = await r.json();
  expect(j.ok === false && j.reason === 'busy_site' && !('tim_email' in j) && mails.length === 1 && mails[0][0] === 'sales_report_cap' && mails[0][1].to === 'rb-agent@example.com' && /limit was reached/.test(mails[0][1].subject), 'the cap: busy, Tim emailed once through the one sender');
  expect(/100 sign-ups in the last 24 hours/.test(mails[0][1].html) && !/\u2014|\u2013/.test(mails[0][1].html), 'the cap email: plain words, no dashes');
  mails = []; answer.report_public_signup = { data: { ok: false, reason: 'busy_site' }, error: null };
  r = await post(form); j = await r.json(); expect(j.reason === 'busy_site' && !mails.length, 'the cap again that day: busy, no second email');
  mails = []; mailFail = true; answer.report_public_signup = { data: { ok: false, reason: 'busy_site', tell_tim: true, tim_email: 'rb-agent@example.com' }, error: null };
  r = await post(form); j = await r.json(); mailFail = false; expect(j.reason === 'busy_site', 'the cap: a failed email to Tim still answers busy');
  delete answer.report_public_signup;
  // a database error is never a dead link: reason "error" (the page keeps the link); only the database's own "closed" is closed
  answer.report_public_report = { data: null, error: { message: 'canceling statement due to statement timeout' } };
  r = await post({ action: 'report', token: TOK }); j = await r.json(); expect(j.ok === false && j.reason === 'error' && !JSON.stringify(j).includes('timeout'), 'report: a database error is "error", never "closed"');
  delete answer.report_public_report;
  const h2 = H.makeHandler({ cors: {}, rpc: async () => { throw new Error('connection reset'); }, sign: async () => ({}), mail: async () => { } });
  const post2 = b => h2(new Request('https://x/f', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(b) }));
  for (const a of [{ action: 'report', token: TOK }, { action: 'photos', token: TOK, ids: [ID1] }, { action: 'open' }]) { r = await post2(a); j = await r.json(); expect(j.ok === false && j.reason === 'error' && !JSON.stringify(j).includes('reset'), 'a database that throws: ' + a.action + ' answers "error": ' + JSON.stringify(j)); }
  r = await post2({ action: 'more', token: TOK, call: true }); j = await r.json(); expect(j.ok === false && j.error === 'Something went wrong. Please try again in a minute.', 'a database that throws: more says so plainly');
  r = await post2(Object.assign({}, form)); j = await r.json(); expect(j.ok === false && /Something went wrong/.test(j.error), 'a database that throws: signup says so plainly');
  const h3 = H.makeHandler({ cors: {}, rpc: db, sign: async () => { throw new Error('storage down'); }, mail: async () => { } });
  r = await h3(new Request('https://x/f', { method: 'POST', body: JSON.stringify({ action: 'report', token: TOK }) })); j = await r.json();
  expect(j.ok === true && j.look.header === null, 'storage down: the report still opens, without the header');

  // (third review) the email's one strict shape: refused at the door before the database, in plain words; the same shape everywhere
  calls = []; mails = [];
  for (const bad of ['rb-robin@example.com,', 'rb-robin@example.com;rb-x.example', 'rb-robin@example.com, rb-x@example.com', 'rb-robin@example.com,rb-x@example.com', 'Rb <rb-robin@example.com>',
    '<rb-robin@example.com>', '"rb robin"@example.com', 'rb robin@example.com', 'rb(robin)@example.com', 'rb:robin@example.com', 'rb\\robin@example.com', 'rb-robin@example',
    'rb-robin@example.c', 'rb-robin@-example.com', 'rb-robin@example..com', 'rb-robin@example.com\nBcc: rb-x@example.com', 'rb-robin@example.com\t,', 'x'.repeat(250) + '@example.com', '', 5]) {
    r = await post(Object.assign({}, form, { email: bad })); j = await r.json();
    expect(r.status === 400 && j.ok === false && j.error === 'Please check your email address', 'signup: refused at the door: ' + JSON.stringify(bad) + ' ' + JSON.stringify(j));
  }
  expect(!calls.some(c => c[0] === 'report_public_signup') && !mails.length, 'signup: none of those reached the database or the sender');
  for (const good of ['rb-robin@example.com', ' Rb-Robin@EXAMPLE.COM ', "rb.o'robin+news@mail.example.com", 'rb_robin@sub-domain.example.org', '\trb-robin@example.com\n']) {
    calls = []; r = await post(Object.assign({}, form, { email: good })); j = await r.json();
    expect(j.ok === true && calls.some(c => c[0] === 'report_public_signup' && c[1].p.email === good.trim()), 'signup: an ordinary email goes on (trimmed; the database lower-cases it): ' + JSON.stringify(good));
  }
  calls = []; r = await post(Object.assign({}, form, { email: 'rb-robin@example.com,', website: 'http://spam' })); j = await r.json();
  expect(calls.some(c => c[0] === 'report_public_signup' && c[1].p_spam === true), 'signup: a robot (the hidden field) still reaches the database to be counted, whatever its email');
  expect(['rb-robin@example.com,', 'rb@example.com;x.y', 'rb@example.com, rb2@example.com', 'Rb <rb@example.com>'].every(e => !H.emailOk(e)) && H.emailOk('Rb@Example.com') && H.emailOk(' rb@example.com '), 'emailOk: one plain address only');
  {
    const fs = require('fs'), RE = H.EMAIL_RE.source;
    const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '068_sales_report.sql'), 'utf8').replace(/''/g, "'");
    const pg = fs.readFileSync(path.join(__dirname, '..', 'src', 'sales-report.js'), 'utf8');
    const built = fs.readFileSync(path.join(__dirname, '..', '..', 'sales-report', 'index.html'), 'utf8');
    expect(mig.split("email ~ '" + RE + "'").length === 2 && mig.split("em !~ '" + RE + "'").length === 2, 'the same shape in the table\'s check and in report_public_signup');
    expect(pg.includes('const EMAIL_OK = /' + RE + '/;') && built.includes('/' + RE + '/'), 'the same shape on the page (source and built)');
    expect(!/\^\[\^@\\s\]\+@/.test(mig) && !/\^\[\^@\\s\]\+@/.test(pg) && !/\^\[\^@\\s\]\+@/.test(fs.readFileSync(path.join(__dirname, '..', '..', 'fn', 'sales_report_handler.ts'), 'utf8')), 'the loose shape is gone from the report\'s page, door and migration');
  }

  // (third review) an IPv6 caller's /48: a second daily key for sign-ups, beside the /64; none for IPv4
  const W = H.wideNet;
  expect(W('2001:db8:aaaa:bbbb:1:2:3:4') === '2001:db8:aaaa::/48' && W('2001:0db8:00aa::1') === '2001:db8:aa::/48' && W('[2001:db8:1:2::9]') === '2001:db8:1::/48' && W('fe80::1%eth0') === 'fe80:0:0::/48', 'wideNet: IPv6 cut to its /48');
  expect(W('203.0.113.7') === '' && W('::ffff:203.0.113.7') === '' && W('unknown') === '' && W('1::2::3') === '' && W('') === '', 'wideNet: IPv4, IPv4 written as IPv6 and nonsense have no second key');
  calls = [];
  await post(form, { 'cf-connecting-ip': '2001:db8:aaaa:1:1234:5678:9abc:def0' });
  await post(form, { 'cf-connecting-ip': '2001:db8:aaaa:2::1' });
  await post(form);
  const su = calls.filter(c => c[0] === 'report_public_signup');
  expect(su.length === 3 && su[0][1].p_net === '2001:db8:aaaa:1::/64' && su[1][1].p_net === '2001:db8:aaaa:2::/64' && su[0][1].p_wide === '2001:db8:aaaa::/48' && su[1][1].p_wide === '2001:db8:aaaa::/48'
    && su[2][1].p_net === '203.0.113.7' && su[2][1].p_wide === null, 'signup: two /64s in one /48 carry the same /48 key; IPv4 none: ' + JSON.stringify(su.map(c => [c[1].p_net, c[1].p_wide])));
  calls = []; await post({ action: 'open' }, { 'cf-connecting-ip': '2001:db8:aaaa:1::1' });
  expect(calls.length === 1 && !('p_wide' in calls[0][1]), 'the /48 key is for sign-ups only');

  // (third review) the greeting: "Hi there" when the first name could read as a web address or is long
  const G = n => (/<p>Hi ([^<]*),<\/p>/.exec(H.linkEmail(n, 'https://packages.dunnerstunner.co.nz/sales-report/#r=' + TOK, null).html) || [])[1];
  expect(G('Robin') === 'Robin' && G('J. Robin') === 'J. Robin' && G('Robin.') === 'Robin.' && G('Mary-Jane') === 'Mary-Jane' && G('A'.repeat(20)) === 'A'.repeat(20), 'greeting: an ordinary first name (a dot not followed by a letter, 20 characters)');
  expect(G('Visit.example') === 'there' && G('J.Robin') === 'there' && G('rb.example.com') === 'there' && G('Ab.Ćd') === 'there' && G('A'.repeat(21)) === 'there' && G('Rbtest Rbtest Rbtestson') === 'there' && G('') === 'there', 'greeting: "Hi there" for a dot followed by a letter, or over 20 characters');

  // the wording on its own
  const le = H.linkEmail('<b>Rob</b>', 'https://packages.dunnerstunner.co.nz/sales-report/#r=' + TOK, null);
  expect(le.html.includes('&lt;b&gt;Rob&lt;/b&gt;') && !le.html.includes('<b>Rob'), 'the name is escaped');
  expect(/Ticked on the form, not said yes on their report yet/.test(H.callEmail({ name: 'Rb', wants: true }).html) && /Not asked for/.test(H.callEmail({ name: 'Rb' }).html)
    && /Said yes on their report/.test(H.callEmail({ name: 'Rb', wants: true, consent: true }).html), 'Tim\'s call email: the form\'s tick shown as wanted only, never as a yes');
  // (fourth review) Tim's call email says what happened: a step on Needs you, or none on a lead he closed or made a file; a lead until he
  // connects, or already connected
  {
    const st = H.callEmail({ name: 'Rb', step: true, connected: false }).html, sc = H.callEmail({ name: 'Rb', step: true, connected: true }).html;
    const ns = H.callEmail({ name: 'Rb', step: false, connected: false }).html, nc = H.callEmail({ name: 'Rb', step: false, connected: true }).html;
    expect(/They are on Needs you, with the call as their next step\./.test(st) && /They are a lead until you tap "I've connected"\./.test(st) && !/No step was made|already connected/.test(st),
      'Tim\'s call email: a step made, not connected yet: Needs you, and a lead until he connects');
    expect(/They are on Needs you, with the call as their next step\./.test(sc) && /You have already connected with them\./.test(sc) && !/until you tap/.test(sc),
      'Tim\'s call email: a step made on a lead he has connected with: says he has connected, never "a lead until"');
    expect(/No step was made, because you have closed this lead or made it a file\./.test(ns) && !/Needs you/.test(ns) && /until you tap/.test(ns)
      && /No step was made/.test(nc) && /You have already connected with them\./.test(nc) && !/Needs you|until you tap/.test(nc),
      'Tim\'s call email: no step (a closed lead or a file): never says Needs you');
    expect(/No step was made/.test(H.callEmail({ name: 'Rb' }).html) && /until you tap/.test(H.callEmail({ name: 'Rb' }).html), 'Tim\'s call email: nothing said either way reads as no step and not connected');
    expect(![st, sc, ns, nc].some(x => /\u2014|\u2013/.test(x)), 'Tim\'s call email: no em or en dashes');
  }
  expect(H.linkFor(new Request('https://x', { headers: { Origin: 'https://packages.dunnerstunner.co.nz' } }), TOK) === 'https://packages.dunnerstunner.co.nz/sales-report/#r=' + TOK, 'the link on the onboarding site');
  const fs = require('fs'), src = fs.readFileSync(path.join(__dirname, '..', '..', 'fn', 'sales_report_handler.ts'), 'utf8') + fs.readFileSync(path.join(__dirname, '..', '..', 'fn', 'sales_report.ts'), 'utf8');
  expect(!/[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]/.test(src) && !/\b0[0-9]{1,2}[ -]?[0-9]{3}[ -]?[0-9]{3,4}\b/.test(src), 'no email address or phone number is written into the function: they come from the profile');
  expect(/from "\.\/offer_public_handler\.ts"/.test(src) && /APP_ORIGINS/.test(src) && /sendMail/.test(src), 'the shared pieces reused: netOf, our sites, the one email sender');
  // (fourth review) the live practice run reads exactly the final 068 text: the kept block is what the builder makes now
  expect(require('child_process').execFileSync(process.execPath, [path.join(__dirname, 'sales-report-rollback.js')], { encoding: 'utf8' }) === fs.readFileSync(path.join(__dirname, 'sales-report-practice.sql'), 'utf8'),
    'tests/sales-report-practice.sql is the block built from the final 068 and the rollback test (rebuild: node onboarding/tests/sales-report-rollback.js > onboarding/tests/sales-report-practice.sql)');
  // (fifth review) the practice block stops at once unless the signing guard is the one expected, and never deletes a sale (live's
  // market_sales_keep refuses one unless an agent is signed in); the stand-in carries live's triggers on the tables the block writes
  {
    const prac = fs.readFileSync(path.join(__dirname, 'sales-report-practice.sql'), 'utf8');
    const body = prac.slice(prac.indexOf('begin\n'));
    expect(/^begin\n(\s*--[^\n]*\n)*\s*if md5\(pg_get_functiondef\('public\.guard_signed_agreement'::regproc\)\) is distinct from '760e3d102c39745128881f89f0bf8534' then\n\s*raise exception/.test(body),
      'the practice block checks the signing guard\'s fingerprint before anything else and stops at once');
    expect(!/delete\s+from\s+public\.market_sales\b/i.test(prac) && /update public\.market_sales set left_out = true, left_out_by = 'rb', left_out_at = now\(\) where source_ref = 'rb-sr-11'/.test(prac),
      'the practice block never deletes a sale: it marks its own one left out');
    const si = fs.readFileSync(path.join(__dirname, 'sales-report-standin.sql'), 'utf8');
    expect(['market_sales_keep BEFORE DELETE ON public.market_sales', 'market_sales_for_sale AFTER INSERT OR UPDATE OF listing_id, addr_key, sold_on, address, suburb ON public.market_sales',
      'market_sales_touch BEFORE UPDATE ON public.market_sales', 'CONSTRAINT TRIGGER sale_corrections_for_sale AFTER INSERT OR DELETE OR UPDATE ON public.sale_corrections',
      'sale_corrections_touch BEFORE UPDATE ON public.sale_corrections', 'suburb_groups_touch BEFORE UPDATE ON public.suburb_groups',
      'guard_header_clip BEFORE INSERT OR DELETE OR UPDATE ON public.header_clips'].every(t => si.includes('CREATE ' + (t.startsWith('CONSTRAINT') ? '' : 'TRIGGER ') + t)),
      'the stand-in has live\'s triggers on the sales, corrections, suburb groups and header clips');
    const mg = f => fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8');
    const more = mg('068_sales_report.sql').split('create function public.report_public_more(')[1].split('end $$;')[0];
    expect(/k\.custom->>'joined_to'/.test(more) && /hops < 5/.test(more) && !/order by \(x\.id = l\.contact_id\) desc/.test(more),
      'report_public_more: after a join it follows the joined_to pointer (at most 5), never "whoever on the lead has the email"');
    // (seventh review) The lock pattern, read from 068's text. A TEXT CHECK ONLY: it shows the statements are written the new way, not
    // that they never deadlock. The proof is tests/sales-report-race.js, run by hand on the local stand-in (two real sessions; it needs
    // PostgreSQL, so this runner can't run it): each of Tim's taps that takes these rows, both ways round, with no deadlock and both
    // sides' changes kept, "busy" and then a retry when Tim holds the lead too long, and copies with the earlier lock statements that
    // deadlock. The pattern: after the sign-up's own row, every row of Tim's records report_public_more changes is taken in one block,
    // each "nowait", the block catching lock_not_available (which lets go of everything it took), pausing and trying again, "busy"
    // after 8 tries; after the block only rows it already holds are locked again. report_public_report runs report_signup_join inside
    // such a block, and the join takes its rows "nowait" before lead_method changes anything.
    const LK = /for (update|no key update|key share|share)( of [a-z]+)?( nowait)?;/g;
    const blk = more.split('for i in 1 .. 8 loop');
    const inBlk = blk.length === 2 ? blk[1].split('exception when lock_not_available')[0] : '', afterBlk = more.split('exception when lock_not_available')[1] || '';
    expect(blk.length === 2 && (blk[0].match(LK) || []).length === 1 && blk[0].includes('select * into s from public.report_signups where id = s.id for update;')
      && (inBlk.match(LK) || []).length === 9 && (inBlk.match(LK) || []).every(x => / nowait;$/.test(x)) && /pg_try_advisory_xact_lock\(hashtext\('lw1-address:'/.test(inBlk)
      && ['from public.leads where id = s.lead_id', 'from public.lead_people y', 'from public.person_links x', 'from public.crm_tasks x', 'from public.crm_profiles x',
        'from public.crm_contacts where id = s.contact_id', "from public.crm_contacts where id = (k.custom->>'joined_to')::uuid", 'from public.crm_contacts where id = l.contact_id for key share nowait',
        'from public.properties where id = l.property_id for key share nowait'].every(x => inBlk.includes(x))
      && (afterBlk.match(LK) || []).length === 2 && (afterBlk.match(/for no key update;   -- \(seventh review\) already held/g) || []).length === 2
      && /if i = 8 then return jsonb_build_object\('ok', false, 'reason', 'busy'\)/.test(afterBlk) && /perform pg_sleep\(least\(0\.05 \* 2 \^ \(i - 1\), 0\.4\)/.test(afterBlk),
      'report_public_more (text check): the sign-up, then every row of Tim\'s it changes "nowait" in one block that tries again, "busy" after 8 tries, then only rows it holds');
    const rep = mg('068_sales_report.sql').split('create function public.report_public_report(')[1].split('end $$;')[0];
    const joinF = mg('068_sales_report.sql').split('create function public.report_signup_join(')[1].split('end $$;')[0];
    const rb = rep.split('for i in 1 .. 8 loop');
    expect(rb.length === 2 && rb[1].split('exception when lock_not_available')[0].includes('perform public.report_signup_join(s.id);') && /'reason', 'busy'/.test(rb[1])
      && (joinF.split('perform public.lead_method(')[0].match(LK) || []).length === 4 && (joinF.split('perform public.lead_method(')[0].match(/ nowait;/g) || []).length === 3
      && (joinF.match(LK) || []).length === 4,
      'report_public_report / report_signup_join (text check): the join runs in a block that tries again, and takes its rows "nowait" before changing any');
    // (eighth review) TEXT CHECKS ONLY (the race test's "archive", "email_off", "lead_closed" and "lead_edited" cases, with the "old8"
    // control, are the proof): once the person and their email's row are held, person_find is asked again and a different answer is
    // treated as busy, so the retry chooses afresh; the open sales report lead is read by id first, then taken by that id "nowait" and
    // checked again, and a lead that drops out is treated as busy, never followed by a new lead in the same try. And the report's own
    // timeframe mark: the want's timeframe is changed only when empty or still the words the report last wrote.
    const preMethod = joinF.split('perform public.lead_method(')[0];
    expect((preMethod.match(/public\.person_find\(/g) || []).length === 2 && preMethod.indexOf('for no key update nowait;') < preMethod.lastIndexOf('public.person_find(')
      && /if cid2 is distinct from cid or mb2 is distinct from mb then\n\s*raise exception using errcode = 'lock_not_available'/.test(preMethod)
      && /if not found or exists \(select 1 from public\.crm_contacts x where x\.id = cid and x\.archived_at is not null\) then\n\s*raise exception using errcode = 'lock_not_available'/.test(preMethod),
      'report_signup_join (text check): person_find asked again once the person and email are held; a changed answer is treated as busy');
    expect(/select l\.id into lid from public\.leads l where [^;]*order by l\.created_at desc, l\.id desc limit 1;\n  if lid is not null then\n    perform 1 from public\.leads l where l\.id = lid and l\.contact_id = cid and l\.status = 'open' and l\.became_file_at is null and l\.came_from like 'Dunedin sales report%'\n     for no key update nowait;\n    if not found then raise exception using errcode = 'lock_not_available'/.test(preMethod)
      && /if lid is distinct from \(select l\.id from public\.leads l [^;]*\) then\n    raise exception using errcode = 'lock_not_available'/.test(preMethod),
      'report_signup_join (text check): the lead read by id, then taken by that id "nowait" and checked again; a lead that drops out is treated as busy');
    expect(/criteria->>'timeframe_by' = 'sales_report' and timeframe = criteria->>'timeframe'/.test(more) && !/timeframe in \('Next 6 months'/.test(more)
      && /jsonb_build_object\('timeframe_by', 'sales_report', 'timeframe', tf\)/.test(more),
      'report_public_more (text check): the want\'s timeframe changed only when empty or still the report\'s own marked words');
    // and the handler passes "busy" on; the page tries once more by itself, then says so (tests/sales-report.test.js clicks through it)
    expect(/const REASONS = \[[^\]]*"busy"[^\]]*\]/.test(src), 'the door passes "busy" on');
    expect(fs.existsSync(path.join(__dirname, 'sales-report-race.js')) && /agent_lead_use_record/.test(fs.readFileSync(path.join(__dirname, 'sales-report-race.js'), 'utf8')),
      'the two-session race check is in the repository (tests/sales-report-race.js), with each of Tim\'s taps');
  }
  // ── (110) the ways in: the report opens at once on the phone, with its own code; the emailed link is never in an answer ──
  {
    const PHONE = 'Ph3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX', NOW = Object.assign({ now: true }, form), mk = (deps) => H.makeHandler(Object.assign({ cors: {}, rpc: db, sign: async (b, ps) => Object.fromEntries(ps.map(p => [p, 'https://rb.supabase.co/' + p])),
      mail: async (kind, msg) => { mails.push([kind, msg]); if (mailFail) throw new Error('SMTP down'); }, signupMs: 0 }, deps || {}));
    const go = async (h2, body) => { const r2 = await h2(new Request('https://x/f', { method: 'POST', headers: { 'Content-Type': 'application/json', 'x-forwarded-for': '203.0.113.7', Origin: 'https://portal.dunnerstunner.co.nz' }, body: JSON.stringify(body) })); return { status: r2.status, text: await r2.text() }; };
    const J2 = async (h2, body) => JSON.parse((await go(h2, body)).text);
    const made = (o) => ({ data: Object.assign({ ok: true, send: true, id: SID, phone: PHONE, token: TOK, first_name: 'Robin', email: 'rb-robin@example.com', contact }, o), error: null });
    const h2 = mk(); calls = []; mails = []; mailFail = false;
    // a new email, and one a sign-up already has (the database then hands over that sign-up's own link): the same answer but for the code
    answer.report_public_signup = made({}); const fresh = await go(h2, NOW), m1 = mails.pop();
    answer.report_public_signup = made({ phone: PHONE.replace('Ph3', 'Qq4'), first_name: 'Someone' }); const known = await go(h2, NOW), m2 = mails.pop();
    expect(fresh.status === known.status && known.text.replace('Qq4', 'Ph3') === fresh.text && fresh.text.length === known.text.length, '110: a new and a known email: the answer is the same, letter for letter, but the code: ' + fresh.text + ' ' + known.text);
    expect(JSON.parse(fresh.text).token === PHONE && JSON.parse(fresh.text).mailed === true && !fresh.text.includes(TOK) && !known.text.includes('Someone') && !fresh.text.includes('example.com'), '110: the phone gets its own code only: ' + fresh.text);
    expect(m1[1].html.includes('#r=' + TOK) && !m1[1].html.includes(PHONE) && m2[1].html.includes('Hi Someone,'), '110: the email carries the emailed link, never the phone\'s code');
    // a robot learns nothing, and its code opens nothing
    answer.report_public_signup = { data: { ok: true, send: false, reason: 'spam' }, error: null }; const bot = JSON.parse((await go(h2, NOW)).text), bot2 = JSON.parse((await go(h2, NOW)).text);
    expect(Object.keys(bot).join() === Object.keys(JSON.parse(fresh.text)).join() && /^[A-Za-z0-9_-]{43}$/.test(bot.token) && bot.token !== bot2.token && bot.mailed === true && !mails.length, '110: a robot gets an answer of the same shape: ' + JSON.stringify(bot));
    // three to this address today: nothing more goes, the report still opens, the answer the same
    answer.report_public_signup = made({ send: false, reason: 'already_sent' }); const cap = await go(h2, NOW); expect(cap.text === fresh.text && !mails.length, '110: past three a day the report still opens: ' + cap.text);
    // the email fails: the report opens, and the page is told
    mailFail = true; calls = []; answer.report_public_signup = made({}); let a = await J2(h2, NOW);
    expect(a.ok === true && a.token === PHONE && a.mailed === false && calls.some(c => c[0] === 'report_public_mailed' && c[1].p_id === SID && c[1].p_error === 'SMTP down'), '110: a failed send: the report opens and says so: ' + JSON.stringify(a)); mailFail = false; mails = [];
    // a page saved from before 110 is told what it knows; and this page with a database from before 110
    a = await J2(h2, form); expect(JSON.stringify(a) === '{"ok":true}' && mails.length === 1, '110: an old page: check your email, no code it would not know what to do with'); mails = [];
    answer.report_public_signup = { data: { ok: true, send: true, id: SID, token: TOK, first_name: 'Robin', email: 'rb-robin@example.com', contact }, error: null };
    a = await J2(h2, NOW); expect(JSON.stringify(a) === '{"ok":true}' && mails.length === 1, '110: an old database: no code, and never the emailed one: ' + JSON.stringify(a)); mails = [];
    answer.report_public_signup = { data: { ok: false, reason: 'busy' }, error: null }; a = await J2(h2, NOW); expect(a.ok === false && a.reason === 'busy', '110: busy is said, so the page tries again');
    // one fixed time, and a slow sender never holds the report back
    answer.report_public_signup = made({}); let t = Date.now(); await J2(mk({ signupMs: 120 }), NOW); expect(Date.now() - t >= 115, '110: the answer goes at its fixed time'); mails = [];
    const bg = []; let freeMail; t = Date.now(); calls = [];
    a = await J2(mk({ background: (w) => bg.push(w), linkWaitMs: 60, mail: () => new Promise((_, no) => { freeMail = () => no(new Error('late')); }) }), NOW);
    expect(a.ok === true && a.token === PHONE && a.mailed === true && Date.now() - t < 1500 && !calls.some(c => c[0] === 'report_public_mailed'), '110: a sender that hangs: the report opens anyway: ' + JSON.stringify(a));
    freeMail(); await Promise.all(bg); expect(calls.some(c => c[0] === 'report_public_mailed' && c[1].p_error === 'late'), '110: and what became of it is still written down');

    // an address that has had its three emails today (nothing is sent) answers no sooner than one whose email is slow to go, on the form and on "Send it again"
    for (const [fnName, body, extra] of [['report_public_signup', NOW, {}], ['report_public_text_email', { action: 'text_email', token: PHONE, email: 'rb-robin@example.com' }, { now: true }]]) for (const ms of [20, 150, 700]) {
      const kept_ = [], slow = mk({ signupMs: 300, background: (w) => kept_.push(w), mail: () => new Promise(r2 => setTimeout(r2, ms)) }), one = async (o) => { answer[fnName] = made(Object.assign({}, extra, o)); const t2 = Date.now(), x = await go(slow, body); return [x.text, Date.now() - t2]; };
      const went = await one({}), capped = await one({ send: false, reason: 'already_sent' }); await Promise.all(kept_);
      expect(went[0] === capped[0] && [went, capped].every(x => x[1] >= 295 && x[1] < 560), '110: ' + fnName + ', a sender taking ' + ms + ' ms: the same answer at the same time as an address past its three a day: ' + JSON.stringify([went[1], capped[1]]));
    }
    mails = []; delete answer.report_public_text_email;

    // an email given on a sale text's page, sent again, or changed
    calls = []; mails = []; answer.report_public_text_email = made({ now: true }); a = await J2(h2, { action: 'text_email', token: PHONE, email: 'rb-robin@example.com' });
    expect(JSON.stringify(a) === '{"ok":true,"open":true,"now":true,"token":"' + PHONE + '","mailed":true}' && mails.length === 1 && mails[0][1].html.includes('#r=' + TOK), '110: text_email opens the report at once: ' + JSON.stringify(a));
    mailFail = true; a = await J2(h2, { action: 'text_email', token: PHONE, email: 'rb-robin@example.com' }); expect(a.open === true && a.mailed === false, '110: text_email: a failed send said'); mailFail = false; mails = [];
    answer.report_public_text_email = made({ now: true, send: false }); a = await J2(h2, { action: 'text_email', token: PHONE, email: 'rb-robin@example.com' }); expect(a.open === true && a.mailed === true && !mails.length, '110: text_email: past three a day nothing goes');
    answer.report_public_text_email = made({}); a = await J2(h2, { action: 'text_email', token: PHONE, email: 'rb-robin@example.com' }); expect(JSON.stringify(a) === '{"ok":true}' && mails.length === 1, '110: text_email with an old database: as before'); mails = [];
    answer.report_public_text_email = made({ now: true, phone: 'N'.repeat(43) }); a = await J2(h2, { action: 'text_email', token: PHONE, email: 'rb-robin@example.com' }); expect(a.token === 'N'.repeat(43) && Object.keys(a).join() === 'ok,open,now,token,mailed' && !JSON.stringify(a).includes(TOK), '110: text_email: a new code is given in the same shape, and never the emailed one: ' + JSON.stringify(a)); mails = [];
    answer.report_public_text_email = { data: { ok: true, open: true, send: false, phone: PHONE }, error: null }; a = await J2(h2, { action: 'text_email', token: PHONE, email: 'rb-robin@example.com' }); expect(JSON.stringify(a) === '{"ok":true,"open":true,"token":"' + PHONE + '"}' && !mails.length, '110: text_email: open already, with its code: ' + JSON.stringify(a));
    // "Use a different email": refused in one way by text_email; by the form, the phone's old code goes to the database (a code's shape only), and changes nothing in the answer
    answer.report_public_text_email = { data: { ok: false, reason: 'other_email' }, error: null }; a = await go(h2, { action: 'text_email', token: PHONE, email: 'rb-new@example.com' }); expect(a.status === 200 && a.text === '{"ok":false,"reason":"other_email"}' && !mails.length, '110: a different email on an open report: ' + a.text);
    { answer.report_public_signup = made({}); const plain_ = await go(h2, NOW), sent = []; for (const old of [PHONE, 'nope', { a: 1 }, 'x'.repeat(44), '']) { calls = []; const r1 = await go(h2, Object.assign({ old }, NOW)); expect(r1.text === plain_.text && r1.status === plain_.status, '110: the old code changes nothing in the answer: ' + r1.text); sent.push(calls.find(c => c[0] === 'report_public_signup')[1].p.old); }
      expect(sent[0] === PHONE && sent.slice(1).every(x => x === undefined), '110: only a code goes to the database as old: ' + JSON.stringify(sent)); mails = [];
      answer.report_public_signup = made({ first_name: null }); await go(h2, NOW); expect(mails.length === 1 && mails[0][1].html.includes('Hi there,'), '110: two names have given one email: "Hi there"'); mails = []; }
    delete answer.report_public_text_email; delete answer.report_public_signup;

    // a reader of Tim's emails: the rows with the open, photos by the tag, and nothing kept
    calls = []; answer.report_public_open_from = { data: { ok: true, reader: true, rows: [[ID1, '1 Rb Street']], groups: [], look, texts: { on: true, ask: {} }, stamp: 'st' }, error: null };
    a = await J2(h2, { action: 'open', from: 'email-december' }); expect(a.reader === true && a.rows.length === 1 && !JSON.stringify(a.look).includes('"path"') && calls.length === 1 && calls[0][1].p_tag === 'email-december' && calls[0][1].p_net === '203.0.113.7', '110: an email reader gets the report: ' + JSON.stringify(calls));
    answer.report_public_open_from = { data: null, error: { message: 'function does not exist' } }; calls = []; a = await J2(h2, { action: 'open', from: 'email' }); expect(a.ok === true && a.homes === 2412 && !a.reader && calls.map(c => c[0]).join() === 'report_public_open_from,report_public_open', '110: an old database: the public page');
    calls = []; a = await J2(h2, { action: 'open' }); expect(calls.map(c => c[0]).join() === 'report_public_open', '110: no tag: the public page only');
    answer.report_public_photos_from = { data: { ok: true, photos: { [ID1]: ['sales/rb/1a.jpg', '../x'] } }, error: null }; calls = [];
    a = await J2(h2, { action: 'photos', from: 'email', ids: [ID1, 'x'], suburb: 'rbvale' }); expect(a.ok === true && a.photos[ID1].length === 1 && calls.length === 1 && calls[0][0] === 'report_public_photos_from' && calls[0][1].p_ids.length === 1 && !('p_suburb' in calls[0][1]), '110: a reader\'s photos, by the tag: ' + JSON.stringify([a, calls]));
    answer.report_public_photos_from = { data: { ok: false, reason: 'busy_network' }, error: null }; a = await J2(h2, { action: 'photos', from: 'email', ids: [ID1] }); expect(a.reason === 'busy_network', '110: their photos have a limit');
    calls = []; a = await J2(h2, { action: 'photos', ids: [ID1] }); expect(a.reason === 'closed' && !calls.length, '110: no code and no tag: no photos');
    a = await J2(h2, { action: 'photos', from: 'email', ids: Array(25).fill(ID1) }); expect(a.reason === 'too_many' && !calls.length, '110: at most 24 at a time');
    calls = []; await J2(h2, { action: 'photos', token: TOK, from: 'email', ids: [ID1] }); expect(calls[0][0] === 'report_public_photos', '110: someone with a link of their own goes by it');
    delete answer.report_public_open_from; delete answer.report_public_photos_from;

    // an email confirmed on a lead Tim has closed: he is emailed once, after the answer, and the page is told nothing of it
    const KEPT = PHONE.replace('Ph3', 'Kp5'), open1 = { data: { ok: true, notice: true, rows: [], look: {}, more: {}, texts: null }, error: null }, who = { id: SID, name: 'Rbtest <b>Rbshut', email: 'rb-shut@example.com', lead_id: ID2, tim_email: 'rb-tim@example.com' };
    for (const [fnName, extra] of [['report_public_report', {}], ['report_public_report_kept', { mine: KEPT }]]) {
      answer[fnName] = open1; answer.report_public_notice = { data: [who], error: null }; calls = []; mails = []; const bg2 = [];
      a = await go(mk({ background: p => bg2.push(p) }), Object.assign({ action: 'report', token: TOK }, extra));
      expect(JSON.parse(a.text).ok === true && !/notice|Rbshut|closed/.test(a.text) && bg2.length === 1, '110 closed lead, ' + fnName + ': the page is not told: ' + a.text); await Promise.all(bg2);
      expect(calls[0][0] === fnName && calls.some(c => c[0] === 'report_public_notice' && c[1].p_token === TOK) && mails.length === 1 && mails[0][0] === 'sales_report_closed' && mails[0][1].to === 'rb-tim@example.com', '110 closed lead: Tim is emailed: ' + JSON.stringify(mails));
      expect(/Rbtest &lt;b&gt;Rbshut/.test(mails[0][1].html) && /mailto:rb-shut@example.com/.test(mails[0][1].html) && /still closed and no step was made/.test(mails[0][1].html) && mails[0][1].html.includes('href="https://portal.dunnerstunner.co.nz/leads/' + ID2 + '">open their lead</a> and tap Reopen') && !/\u2014|\u2013/.test(mails[0][1].subject + mails[0][1].html), '110 closed lead: what the email says: ' + mails[0][1].html);
      expect(JSON.stringify(calls.filter(c => c[0] === 'report_public_mailed').map(c => c[1])) === JSON.stringify([{ p_id: SID, p_kind: 'closed', p_error: null }]), '110 closed lead: and marked told');
      delete answer[fnName];
    }
    answer.report_public_report = open1; mailFail = true; calls = []; mails = []; a = await J2(h2, { action: 'report', token: TOK });
    expect(a.ok === true && calls.some(c => c[0] === 'report_public_mailed' && c[1].p_kind === 'closed' && c[1].p_error === 'SMTP down'), '110 closed lead: one that did not go is kept for the next opening'); mailFail = false;
    answer.report_public_notice = { data: [Object.assign({}, who, { tim_email: null })], error: null }; calls = []; mails = []; a = await J2(h2, { action: 'report', token: TOK });
    expect(a.ok === true && !mails.length && !calls.some(c => c[0] === 'report_public_mailed'), '110 closed lead: with no address for Tim nothing is marked told');
    answer.report_public_report = { data: Object.assign({}, open1.data, { notice: undefined }), error: null }; calls = []; a = await J2(h2, { action: 'report', token: TOK }); expect(a.ok === true && calls.length === 1, '110: any other opening asks nothing more');
    delete answer.report_public_report; delete answer.report_public_notice; mails = [];
    // sale texts from a phone whose rows are busy: said, so the page asks them to try again, never that it was kept
    answer.report_public_texts = { data: { ok: false, reason: 'busy' }, error: null }; a = await J2(mk({ texts: { ready: () => true, send: async () => ({ ok: true }), replies: async () => [], confirm: async () => true } }), { action: 'texts', token: PHONE, suburbs: ['Rbvale'], mobile: '029 9999 9901' });
    expect(a.ok === false && a.reason === 'busy', '110: texts: busy is said: ' + JSON.stringify(a)); delete answer.report_public_texts;

    // Tim's email about a call: a typed email is said to be only typed, and never a link to write to
    let e = H.callEmail({ name: 'Rb <b>', email: null, email_typed: 'rb-typed@example.com', mobile: '029 9999 9901', via: 'online', step: true }).html;
    expect(e.includes('rb-typed@example.com (typed, not confirmed)') && !e.includes('mailto:') && e.includes('They are on Needs you') && !/\u2014|\u2013/.test(e), '110: a call with a typed email: ' + e);
    // a phone that typed a known email: only what is true (the lead's step, or none because it is a file; where the answers are)
    e = H.callEmail({ name: 'Rb', email_typed: 'rb-typed@example.com', repeat: 'step', step: true }).html;
    expect(/hasn't opened the link we emailed, so who they are is not confirmed/.test(e) && /The lead with that email is on Needs you now/.test(e) && /under From the sales report\./.test(e) && !/lead's notes/.test(e) && !/closed this lead/.test(e) && !/connected/.test(e) && !/\u2014|\u2013/.test(e), '110: a call from a phone that typed a known email: ' + e);
    e = H.callEmail({ name: 'Rb', email_typed: 'rb-typed@example.com', repeat: 'file', step: false }).html; expect(/No step was made, because you have made the lead with that email a file/.test(e) && !/Needs you/.test(e), '110: and when the lead is a file: ' + e);
    e = H.callEmail({ name: 'Rb', email_typed: 'rb-typed@example.com', repeat: 'closed', step: false }).html; expect(/No step was made, because the lead with that email is closed or removed\. This email has what this phone gave\./.test(e) && !/Needs you|on that lead/.test(e), '110: and when the lead is closed: ' + e);
    e = H.callEmail({ name: 'Rb', email_typed: 'rb-typed@example.com', repeat: 'busy', step: false }).html; expect(/If that lead isn't on Needs you, this call is not a step there yet/.test(e) && !/closed|a file/.test(e), '110: and when he had that lead just then: ' + e);
    e = H.callEmail({ name: 'Rb', email: 'rb@example.com', phone: true, step: true }).html; expect(/They asked on the phone that signed up\. The email was confirmed on another device\. They are on Needs you/.test(e) && !/another phone|not confirmed/.test(e), '110: the phone that signed up, its email confirmed elsewhere: ' + e);
    e = H.callEmail({ name: 'Rbsam Rbtwo', email_typed: 'rb-typed@example.com', repeat: 'step', step: true, confirmed: true }); expect(e.subject.includes('Rbsam Rbtwo asked you to call') && /\(confirmed, also given under another name\)/.test(e.html) && /They have opened the link we emailed, so the email is theirs too, but the lead with it is under another name\./.test(e.html) && !/not confirmed/.test(e.html) && !/\u2014|\u2013/.test(e.html), '110: a call from another name that has confirmed: ' + e.html);
    e = H.closedEmail({ name: 'Rbsam Rbtwo', lead_name: 'Rbjo <i>Rbone', email: 'rb-typed@example.com', lead_id: ID2 }).html; expect(/You had already closed the lead with that email, Rbjo &lt;i&gt;Rbone, so it is still closed/.test(e) && />open that lead</.test(e) && !/their lead/.test(e), '110: another name on a closed lead: ' + e);
    expect(H.callEmail({ name: 'Rb', email: 'rb@example.com' }).html.includes('mailto:rb@example.com'), '110: a confirmed email is a link, as before');
  }

  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => console.log(JSON.stringify({ errs: ['crashed: ' + e.stack] })));
