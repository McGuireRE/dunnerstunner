// PDFs for the tests of any other document in Doc signer (doc-any.test.js), made up here: plain ones, turned, cropped and offset pages, a form, a comment, and a locked one.
const L = require('/opt/npm-tools/node_modules/pdf-lib'), crypto = require('crypto'), PDFJS = '/opt/npm-tools/node_modules/pdfjs-dist/legacy/build/pdf.mjs';
const WORDS = ['Trial consent for the garden day', 'The people named below say yes to the garden day going ahead on the lawn', 'They will bring chairs, tidy up and leave by dark', 'Sign here'];
// o: { pages, size, turn, crop [x, y, w, h], at [x, y] (where the page starts), words, form, note }. words: false, a page with a line and no text, as a scan has
async function make(o) {
  o = o || {}; const d = await L.PDFDocument.create(), f = await d.embedFont(L.StandardFonts.Helvetica), n = o.pages || 1, [w, h] = o.size || [595, 842], [ax, ay] = o.at || [0, 0], c = o.crop || [ax, ay, w, h];
  for (let i = 0; i < n; i++) { const p = d.addPage([w, h]); if (o.at) p.setMediaBox(ax, ay, w, h); if (o.crop) p.setCropBox(...o.crop); if (o.turn && (!o.only || o.only === i + 1)) p.setRotation(L.degrees(o.turn));
    if (o.words !== false) (o.words || WORDS).forEach((t, j) => p.drawText(t + (n > 1 ? ' ' + (i + 1) : ''), { x: c[0] + 30, y: c[1] + c[3] - 60 - j * 40, size: 12, font: f })); p.drawLine({ start: { x: c[0] + 30, y: c[1] + 90 }, end: { x: c[0] + 200, y: c[1] + 90 } });
    if (o.note) { const r = d.context.register(d.context.obj({ Type: 'Annot', Subtype: 'FreeText', Rect: [ax + 50, ay + 50, ax + 150, ay + 80], Contents: L.PDFString.of('A note'), DA: L.PDFString.of('/Helv 10 Tf 0 g') })); p.node.set(L.PDFName.of('Annots'), d.context.obj([r])); }
    if (o.form && !i) { const t = d.getForm().createTextField('who'); t.setText('Filled in already'); t.addToPage(p, { x: c[0] + 30, y: c[1] + 200, width: 200, height: 24 }); } }
  return Buffer.from(await d.save({ useObjectStreams: false }));
}
const rc4 = (key, b) => { const s = Array.from({ length: 256 }, (_, i) => i); let j = 0; for (let i = 0; i < 256; i++) { j = (j + s[i] + key[i % key.length]) & 255; [s[i], s[j]] = [s[j], s[i]]; } const out = Buffer.alloc(b.length); let i = 0; j = 0; for (let k = 0; k < b.length; k++) { i = (i + 1) & 255; j = (j + s[i]) & 255; [s[i], s[j]] = [s[j], s[i]]; out[k] = b[k] ^ s[(s[i] + s[j]) & 255]; } return out; };
// the oldest kind of lock (RC4, 40 bit). open: the password to open it, or '' for one anybody can read but nobody should change
function locked(open) {
  const PAD = Buffer.from('28BF4E5E4E758A4164004E56FFFA01082E2E00B6D0683E802F0CA9FE6453697A', 'hex'), pw = s => Buffer.concat([Buffer.from(s, 'latin1'), PAD]).subarray(0, 32), md5 = b => crypto.createHash('md5').update(b).digest(), id = Buffer.alloc(16, 7), P = Buffer.from([0xc0, 0xff, 0xff, 0xff]);
  const O = rc4(md5(pw('owner')).subarray(0, 5), pw(open || '')), key = md5(Buffer.concat([pw(open || ''), O, P, id])).subarray(0, 5), U = rc4(key, PAD), txt = Buffer.from('BT /F1 12 Tf 40 700 Td (Locked words) Tj ET', 'latin1'), enc = rc4(md5(Buffer.concat([key, Buffer.from([4, 0, 0, 0, 0])])).subarray(0, 10), txt), hex = b => '<' + b.toString('hex') + '>';
  const objs = ['<</Type/Catalog/Pages 2 0 R>>', '<</Type/Pages/Kids[3 0 R]/Count 1>>', '<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 4 0 R/Resources<</Font<</F1<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>>>>>>>', null, `<</Filter/Standard/V 1/R 2/O ${hex(O)}/U ${hex(U)}/P -64>>`];
  let out = Buffer.from('%PDF-1.4\n'), at = []; objs.forEach((s, i) => { at.push(out.length); out = Buffer.concat([out, Buffer.from(`${i + 1} 0 obj\n`), s === null ? Buffer.concat([Buffer.from(`<</Length ${enc.length}>>\nstream\n`), enc, Buffer.from('\nendstream')]) : Buffer.from(s), Buffer.from('\nendobj\n')]); });
  return Buffer.concat([out, Buffer.from(`xref\n0 6\n0000000000 65535 f \n${at.map(n => String(n).padStart(10, '0') + ' 00000 n \n').join('')}trailer\n<</Size 6/Root 1 0 R/Encrypt 5 0 R/ID[${hex(id)}${hex(id)}]>>\nstartxref\n${out.length}\n%%EOF\n`)]);
}
// every word where a reader shows it, from the top left of the page as it is seen, and the size of that page
async function seen(bytes) {
  const lib = await import(PDFJS), d = await lib.getDocument({ data: new Uint8Array(bytes), verbosity: 0 }).promise, out = [];
  for (let n = 1; n <= d.numPages; n++) { const p = await d.getPage(n), v = p.getViewport({ scale: 1 }), t = await p.getTextContent(); out.push({ w: Math.round(v.width), h: Math.round(v.height), turn: p.rotate, words: t.items.filter(i => i.str.trim()).map(i => { const [x, y] = v.convertToViewportPoint(i.transform[4], i.transform[5]); return [i.str, Math.round(x), Math.round(y)]; }) }); }
  return out;
}
module.exports = { make, locked, seen, WORDS };
