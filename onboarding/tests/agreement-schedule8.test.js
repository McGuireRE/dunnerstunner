// Buyer development: Schedule 8 (Marketing Development) on the agreement PDF, and every agreement without it byte for byte the same as the
// builder on main before it came (cb072b7). Built with the real edge function code (fn/pdf.ts) in Deno and read back with pdftotext.
const { execFileSync } = require('child_process'); const fs = require('fs'), path = require('path');
const root = path.join(__dirname, '..', '..'), out = path.join(__dirname, 'out'); fs.mkdirSync(out, { recursive: true });
try {
  const before = path.join(out, 'pdf_before_schedule8.ts'); fs.writeFileSync(before, execFileSync('git', ['-C', root, 'show', 'cb072b7:fn/pdf.ts'], { encoding: 'utf8' }));
  const res = execFileSync('deno', ['run', '-A', path.join(__dirname, 'schedule8-check.ts'), root, out, before], { encoding: 'utf8', timeout: 240000, stdio: ['ignore', 'pipe', 'pipe'] });
  console.log(JSON.stringify(JSON.parse(res.slice(res.indexOf('{'))), null, 1));
} catch (e) { console.log(JSON.stringify({ errs: ['PDF check could not run: ' + String(e.stderr || e.message).slice(-1500)] }, null, 1)); }
