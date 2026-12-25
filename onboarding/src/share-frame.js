// Draws the fixed part of the Dunedin Sales Report's link picture (Tim, 18 December 2026: design C): the cream side with its words and
// logo, the red rule, and the red "Get the report" button, with the photo's place left clear. The portal lays it over the photo Tim picks
// (share-core.js), so the words and fonts are the same to the pixel on every phone, whatever fonts it has.
// Run only when the design changes, never as part of the build:  node onboarding/src/share-frame.js
// It writes onboarding/assets/share/sales-report-frame.png. tests/share-picture.test.js holds it against sales-report/share.jpg.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const R = path.join(__dirname, '..'), b64 = f => fs.readFileSync(path.join(R, f)).toString('base64');
const font = (fam, file, w, st) => `@font-face{font-family:'${fam}';src:url(data:font/woff2;base64,${b64('assets/fonts/' + file)}) format('woff2');font-weight:${w};font-style:${st || 'normal'}}`;
const html = `<!doctype html><html><body><style>${font('Barlow', 'barlow-latin-500-normal.woff2', 500)}${font('Barlow', 'barlow-latin-600-normal.woff2', 600)}${font('Cormorant Garamond', 'cormorant-garamond-latin-500-normal.woff2', 500)}${font('Cormorant Garamond', 'cormorant-garamond-latin-400-italic.woff2', 400, 'italic')}
*{box-sizing:border-box;margin:0;padding:0}body{width:1200px;height:630px;overflow:hidden;font-family:Barlow;-webkit-font-smoothing:antialiased}
.panel{position:absolute;left:0;top:0;width:600px;height:630px;background:#f6f1ea}
.rule{position:absolute;left:596px;top:0;width:8px;height:630px;background:#d9432c}
.t{position:absolute;left:56px;top:52px;width:510px;color:#1d1b1a}
.kick{font:600 22px/1 Barlow;letter-spacing:.18em;text-transform:uppercase;color:#d9432c}
.h{font-family:'Cormorant Garamond';font-weight:500;line-height:.98;letter-spacing:-.01em;font-size:66px;margin:18px 0 20px}.h i{font-style:italic;font-weight:400;color:#d9432c}
.sub{font:500 26px/1.3 Barlow;color:#3d3936}
.logo{position:absolute;left:56px;bottom:46px;height:62px}
.pill{position:absolute;right:36px;bottom:40px;display:inline-block;background:#d9432c;color:#fff;font:600 24px/1 Barlow;padding:16px 26px;border-radius:999px}</style>
<div class="panel"></div><div class="rule"></div>
<div class="t"><div class="kick">Dunedin Sales Report</div><div class="h">Every home sold in Dunedin, <i>suburb by suburb</i></div><div class="sub">Prices, photos and a chart for your suburb. Free.</div></div>
<img class="logo" src="data:image/png;base64,${b64('src/logo-light.png')}"><div class="pill">Get the report</div></body></html>`;
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1 });
  await p.setContent(html); await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(200);
  const out = path.join(R, 'assets', 'share', 'sales-report-frame.png'); fs.mkdirSync(path.dirname(out), { recursive: true });
  await p.screenshot({ path: out, type: 'png', omitBackground: true }); await b.close();
  console.log('drawn', out, fs.statSync(out).size, 'bytes');
})();
