// "Save my contact": the contact-card edge function (fn/contact_card_handler.ts, migration 112), with fakes for the database, his picture and the clock:
// no network. The card (vCard 3.0): names, escaping, folding, the address, each link with its label, his face; what is off is not on it. The door:
// GET and HEAD, one kind of address, hammering, a picture that fails or hangs never stops the card, a fault never says why. Made-up people.
const path = require('path');
(async () => {
  const errs = [], expect = (c, m) => { if (!c) errs.push(m); }, H = await import(path.join(__dirname, '..', '..', 'fn', 'contact_card_handler.ts'));
  const CARD = () => ({ name: 'Rbsb Aroha M\u0101ori-Agent', role: 'Real Estate Agent', company: 'Rb; Real, Estate', licence: 'Licensed Rb | REA Act 2008', phone: '021 000 0111', email: 'rbsb@example.com', photo_path: 'profile/rbsb-1.jpg',
    office: 'Ground Floor, 1 Rbsb Street, Central Rbvale 9999', website: 'example.com', facebook: 'rbsb.page', channels: [{ key: 'call', value: '' }, { key: 'whatsapp', value: '+64 21 000 0111' }, { key: 'messenger', value: 'rbsb.me' }, { key: 'signal', value: '021 000 0111' }, { key: 'form', value: '' }] });
  const JPG = Uint8Array.from({ length: 9001 }, (_, i) => [0xff, 0xd8, 0xff, 0xe0][i] ?? i % 251);
  let card = CARD(), photo = async () => JPG, fault = false, asked = [], t = 0; const logs = [], was = console.error; console.error = (...a) => logs.push(a.join(' '));
  const h = H.makeHandler({ card: async () => { asked.push('card'); if (fault) throw new Error('relation site_profile'); return card; }, photo: async p => { asked.push(p); return photo(p); }, now: () => t });
  const get = (tail = 'tim.vcf', o) => h(new Request('https://x.supabase.co/functions/v1/contact-card/' + tail, Object.assign({ headers: { 'x-forwarded-for': '203.0.113.7' } }, o)));
  const read = async () => { t += 60000; const raw = await (await get()).text(); return { raw, L: raw.replace(/\r\n /g, '').split('\r\n') }; };

  // ── the card ──
  let r = await get(), raw = await r.text(), L = raw.replace(/\r\n /g, '').split('\r\n');
  expect(r.status === 200 && r.headers.get('content-type') === 'text/vcard; charset=utf-8' && r.headers.get('content-disposition') === 'inline; filename="Rbsb Aroha Maori Agent.vcf"' && /noindex/.test(r.headers.get('x-robots-tag')) && !r.headers.get('set-cookie') && r.headers.get('cache-control') === 'no-cache', 'a contact card, shown rather than saved to Files: ' + JSON.stringify([...r.headers]));
  expect(raw.startsWith('BEGIN:VCARD\r\nVERSION:3.0\r\n') && raw.endsWith('\r\nEND:VCARD\r\n') && !/[^\r]\n/.test(raw) && raw.split('\r\n').every(l => Buffer.byteLength(l) <= 75), 'the standard\'s lines, 75 bytes at most');
  const want = ['N:M\u0101ori-Agent;Rbsb Aroha;;;', 'FN:Rbsb Aroha M\u0101ori-Agent', 'ORG:Rb\\; Real\\, Estate', 'TITLE:Real Estate Agent', 'TEL;TYPE=CELL,VOICE:+64210000111', 'EMAIL;TYPE=INTERNET,WORK:rbsb@example.com',
    'ADR;TYPE=WORK:;;Ground Floor\\, 1 Rbsb Street;Central Rbvale;;9999;New Zealand', 'item1.URL:https://example.com', 'item1.X-ABLabel:Website', 'item2.URL:https://wa.me/64210000111', 'item2.X-ABLabel:WhatsApp', 'item3.URL:https://m.me/rbsb.me', 'item3.X-ABLabel:Messenger',
    'item4.URL:https://signal.me/#p/+64210000111', 'item4.X-ABLabel:Signal', 'item5.URL:https://www.facebook.com/rbsb.page', 'item5.X-ABLabel:Facebook', 'NOTE:Licensed Rb | REA Act 2008'];
  want.forEach(w => expect(L.includes(w), 'on the card: ' + w)); expect(L.length === want.length + 5, 'and nothing else: ' + L.length);
  const p = L.find(l => l.startsWith('PHOTO')); expect(p && p.startsWith('PHOTO;ENCODING=b;TYPE=JPEG:') && Buffer.from(p.split(':')[1], 'base64').equals(Buffer.from(JPG)), 'his face, whole');
  // off is off, and odd details never make a line of their own
  card = Object.assign(CARD(), { phone: null, email: '', office: '', website: '', facebook: 'a/b', licence: '', company: '', role: '', channels: [{ key: 'whatsapp', value: 'x' }, { key: 'nope', value: 'y' }, null], photo_path: null, name: 'Rbsb' }); let c = await read();
  expect(c.L.join('|') === 'BEGIN:VCARD|VERSION:3.0|N:;Rbsb;;;|FN:Rbsb|END:VCARD|', 'what is off or empty is left out: ' + c.L.join('|'));
  card = Object.assign(CARD(), { name: 'Rb\r\nTEL:+6400000000', licence: 'a\\b\u2028c' }); c = await read(); expect(c.L.filter(l => /^TEL/.test(l)).length === 1 && c.L.includes('NOTE:a\\\\b c'), 'a new line inside a detail never starts another');
  const pl = v => { const a = H.place(v); return [a.street, a.town, a.code].join('/'); };
  expect(pl('1 Rb Street') === '1 Rb Street//' && pl('1 Rb Street, Rbvale') === '1 Rb Street/Rbvale/' && pl('Level 2, 1 Rb Street, Rbvale, 9999') === 'Level 2, 1 Rb Street/Rbvale/9999' && pl('') === '//', 'an address written another way');
  expect(H.intl('+61 400 000 000') === '+61400000000' && H.intl('(021) 000-0111') === '+64210000111' && H.intl('') === '', 'numbers');
  const big = 'x'.repeat(500000), at0 = Date.now(), fb = H.fold(big); expect(fb.replace(/\r\n /g, '') === big && fb.split('\r\n').every(l => l.length <= 75) && Date.now() - at0 < 400 && H.fold('x'.repeat(75)).length === 75 && H.fold('\u0101'.repeat(38)).split('\r\n').length === 2, 'a big picture is folded quickly and whole');

  // ── his picture never holds the card up ──
  card = CARD();
  for (const [f, m] of [[async () => null, 'missing'], [async () => { throw new Error('x'); }, 'failing'], [async () => new Uint8Array(H.MAX_PHOTO + 1).fill(0xff), 'huge'], [async () => Buffer.from('<html>not a picture</html>'), 'not a picture']]) { photo = f; c = await read(); expect(c.L.includes('FN:Rbsb Aroha M\u0101ori-Agent') && !c.L.some(l => /^PHOTO/.test(l)), 'a picture that is ' + m); }
  photo = () => new Promise(() => { }); const at = Date.now(); c = await read(); expect(c.L.includes('END:VCARD') && !/PHOTO/.test(c.raw) && Date.now() - at < H.PHOTO_MS + 1500, 'a picture that never comes'); photo = async () => JPG;
  asked = []; card.photo_path = '../private/x.jpg'; c = await read(); expect(asked.join() === 'card' && !/PHOTO/.test(c.raw), 'only a picture of his own is ever fetched: ' + asked); card = CARD();

  // ── the door ──
  t += 60000; asked = []; r = await get('tim-mcguire.vcf', { method: 'HEAD' }); expect(r.status === 200 && asked.join() === 'card' && !(await r.text()) && /vcard/.test(r.headers.get('content-type')), 'a look without the card');
  asked = []; for (const bad of ['', 'tim', 'tim.vcf/', 'tim.vcf.html', '%27.vcf', 'a'.repeat(81) + '.vcf']) { r = await get(bad); expect(r.status === 404 && !asked.length, 'not the card\'s address: ' + bad.slice(0, 20)); }
  r = await get('tim.vcf', { method: 'POST', body: 'x' }); expect(r.status === 405 && r.headers.get('allow') === 'GET, HEAD' && !asked.length, 'nothing is taken in');
  card = null; r = await get(); expect(r.status === 404, 'no card yet'); card = CARD();
  fault = true; r = await get(); const said = await r.text(); expect(r.status === 503 && !/relation|profile/.test(said + logs.join()) && r.headers.get('cache-control') === 'no-store', 'a fault: try again, never why, never kept: ' + said); fault = false;
  t += 60000; for (let i = 0; i < H.PER_MINUTE; i++) await get('x'); r = await get(); expect(r.status === 429 && (await get('tim.vcf', { headers: { 'x-forwarded-for': '203.0.113.8' } })).status === 200, 'one network hammering is told to wait, and nobody else is');
  t += 60000; expect((await get()).status === 200, 'and is let in again a minute later');
  console.error = was; console.log(JSON.stringify({ errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ["crashed"] }, null, 1)); process.exit(1); });
