// PDFs for the tests of any other document in Doc signer (doc-any.test.js), made up here: plain ones, turned, cropped and offset pages, a form, a comment, and a locked one.
const L = require('/opt/npm-tools/node_modules/pdf-lib'), crypto = require('crypto'), PDFJS = '/opt/npm-tools/node_modules/pdfjs-dist/legacy/build/pdf.mjs';
const WORDS = ['Trial consent for the garden day', 'The people named below say yes to the garden day going ahead on the lawn', 'They will bring chairs, tidy up and leave by dark', 'Sign here'];
// o: { pages, size, turn, crop [x, y, w, h], at [x, y] (where the page starts), words, form, note, backwards, field, stamp, signed, xfa, noLook, badCrop }. backwards: its corners the other way
// round; field: [x, y, w, h], an empty box with a white back; stamp: the same, a sticker; signed: signed digitally; xfa: a kind of live form; noLook: a field with words and no picture of them; words: false, a page with a line and no text, as a scan has
async function make(o) {
  o = o || {}; const d = await L.PDFDocument.create(), f = await d.embedFont(L.StandardFonts.Helvetica), n = o.pages || 1, [w, h] = o.size || [595, 842], [ax, ay] = o.at || [0, 0], c = o.crop || [ax, ay, w, h];
  for (let i = 0; i < n; i++) { const p = d.addPage([w, h]); if (o.at) p.setMediaBox(ax, ay, w, h); if (o.crop) p.setCropBox(...o.crop); if (o.turn && (!o.only || o.only === i + 1)) p.setRotation(L.degrees(o.turn));
    if (o.words !== false) (o.words || WORDS).forEach((t, j) => p.drawText(t + (n > 1 ? ' ' + (i + 1) : ''), { x: c[0] + 30, y: c[1] + c[3] - 60 - j * 40, size: 12, font: f })); p.drawLine({ start: { x: c[0] + 30, y: c[1] + 90 }, end: { x: c[0] + 200, y: c[1] + 90 } });
    if (o.note) { const r = d.context.register(d.context.obj({ Type: 'Annot', Subtype: 'FreeText', Rect: [ax + 50, ay + 50, ax + 150, ay + 80], Contents: L.PDFString.of('A note'), DA: L.PDFString.of('/Helv 10 Tf 0 g') })); p.node.set(L.PDFName.of('Annots'), d.context.obj([r])); }
    if (o.form && !i) { const t = d.getForm().createTextField('who'); t.setText('Filled in already'); t.addToPage(p, { x: c[0] + 30, y: c[1] + 200, width: 200, height: 24 }); if (o.noLook) { d.save = (sv => async a => { t.acroField.getWidgets().forEach(z => z.dict.delete(L.PDFName.of('AP'))); return sv.call(d, Object.assign({ updateFieldAppearances: false }, a)); })(d.save); } }
    if (o.field && !i) d.getForm().createTextField('sign').addToPage(p, { x: o.field[0], y: o.field[1], width: o.field[2], height: o.field[3], backgroundColor: L.rgb(1, 1, 1) });
    if (o.ticks && !i) { const k = d.getForm(); ['yes', 'no'].forEach((n, j) => { const b = k.createCheckBox(n); b.addToPage(p, { x: c[0] + 300 + j * 40, y: c[1] + 200, width: 20, height: 20 }); if (!j) b.check(); }); }
    const C = d.context, N = L.PDFName.of, annot = a => { const r = C.register(C.obj(a)), l = p.node.Annots(); if (l) l.push(r); else p.node.set(N('Annots'), C.obj([r])); return r; };
    if (o.stamp && !i) { const [x, y, w1, h1] = o.stamp, ap = C.register(C.flateStream('1 0.9 0 rg 0 0 10 10 re f', { Type: 'XObject', Subtype: 'Form', BBox: [0, 0, 10, 10] })); annot({ Type: 'Annot', Subtype: 'Stamp', Rect: [x + w1, y + h1, x, y], F: 4, AP: { N: ap } }); }
    if (o.signed && !i) { const v = C.register(C.obj({ Type: 'Sig', Filter: 'Adobe.PPKLite', SubFilter: 'adbe.pkcs7.detached', ByteRange: [0, 10, 20, 10], Contents: L.PDFHexString.of('00ff') })), w1 = annot({ Type: 'Annot', Subtype: 'Widget', FT: 'Sig', T: L.PDFString.of('Signature1'), V: v, Rect: [60, 300, 200, 340], F: 4 }); d.catalog.set(N('AcroForm'), C.obj({ Fields: [w1], SigFlags: 3 })); }
    if (o.xfa && !i) { d.catalog.set(N('AcroForm'), C.obj({ Fields: [], XFA: L.PDFString.of('<xdp/>') })); }
    if (o.backwards) p.node.set(N('MediaBox'), C.obj([ax + w, ay + h, ax, ay])); if (o.badCrop) p.node.set(N('CropBox'), C.obj([ax + w - 20, ay + h - 30, ax + 20, ay + 30])); }
  if (o.above) d.catalog.Pages().set(L.PDFName.of('Rotate'), d.context.obj(o.above));   // turned by what the page is part of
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
// how much dark ink a reader shows in a box of page n, as a share of it, the box in page points from the bottom left. Drawn by pdf.js in the test's own page g
const ink = (g, bytes, n, b) => g.evaluate(async ([b64, n, b]) => {
  const at = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@6.2.108/', lib = await import(at + 'build/pdf.min.mjs'); lib.GlobalWorkerOptions.workerSrc = lib.GlobalWorkerOptions.workerSrc || at + 'build/pdf.worker.min.mjs';
  const s = atob(b64), a = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) a[i] = s.charCodeAt(i); const d = await lib.getDocument({ data: a, standardFontDataUrl: at + 'standard_fonts/' }).promise, p = await d.getPage(n), v = p.getViewport({ scale: 2 }), c = document.createElement('canvas'); c.width = v.width; c.height = v.height; const x = c.getContext('2d');
  await p.render({ canvasContext: x, canvas: c, viewport: v }).promise; const q = x.getImageData(Math.round(b.x * 2), Math.round(c.height - (b.y + b.h) * 2), Math.round(b.w * 2), Math.round(b.h * 2)).data; let k = 0; for (let i = 0; i < q.length; i += 4) if (q[i] * .3 + q[i + 1] * .59 + q[i + 2] * .11 < 130) k++; return k / (q.length / 4);
}, [Buffer.from(bytes).toString('base64'), n, b]);
module.exports = { make, locked, seen, ink, WORDS };
