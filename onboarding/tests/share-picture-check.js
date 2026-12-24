// Is Tim's saved picture for the Dunedin Sales Report really at its public address? Run before the report's page names it (build.py,
// SHARE_PICTURE), and again after. It only reads:  node onboarding/tests/share-picture-check.js
// It says yes (and ends with 0) only for a 1200 x 630 JPEG anyone can open; anything else says why and ends with 1.
const fs = require('fs'), path = require('path');
const js = fs.readFileSync(path.join(__dirname, '..', 'src', 'app.js'), 'utf8'), SHARE = require('../src/share-core.js');
const url = process.argv[2] || (/const SB_URL = '(https:\/\/[a-z0-9]+\.supabase\.co)'/.exec(js)[1] + '/storage/v1/object/public/site-public/' + SHARE.PATH);
const size = b => { for (let i = 2; i < b.length - 9;) { if (b[i] !== 0xFF) return ''; const m = b[i + 1]; if (m >= 0xC0 && m <= 0xC2) return b.readUInt16BE(i + 7) + ' x ' + b.readUInt16BE(i + 5); i += 2 + b.readUInt16BE(i + 2); } return ''; };
(async () => {
  let why = ''; try { const r = await fetch(url + '?check=' + Date.now()), b = Buffer.from(await r.arrayBuffer()), t = r.headers.get('content-type') || '';
    if (!r.ok) why = 'nothing there (' + r.status + ')'; else if (t !== 'image/jpeg' || b[0] !== 0xFF || b[1] !== 0xD8) why = 'not a JPEG (' + t + ')'; else if (size(b) !== SHARE.W + ' x ' + SHARE.H) why = 'the wrong size (' + (size(b) || 'unreadable') + ')'; else console.log('YES. A 1200 x 630 JPEG, ' + Math.round(b.length / 1000) + ' KB, is at ' + url);
  } catch (e) { why = 'it could not be read (' + e.message + ')'; }
  if (why) { console.log('NO: ' + why + '. Leave SHARE_PICTURE at 0. ' + url); process.exitCode = 1; }
})();
