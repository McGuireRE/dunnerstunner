// The Tell Claude test connection (fn/tell_claude_test_tools.ts, TELL-CLAUDE-PLAN.md): made-up people only, a check word on every answer,
// nothing said is logged or repeated, no database or secret anywhere near it, and a door that shuts itself. No network.
const path = require('path'), fs = require('fs'), F = f => path.join(__dirname, '..', '..', 'fn', f);
(async () => {
  const errs = [], expect = (c, m) => { if (!c) errs.push(m); };
  const H = await import(F('tell_claude_test_tools.ts')), logs = [];
  let n = 0; const T = H.makeTools({ random: () => [0.05, 0.5][n++ % 2], log: l => logs.push(l) });
  const ok = s => /Check word: kowhai 55\. .*nothing was saved\.$/.test(s);
  let r = T.find_person({ name: 'pat' }); expect(ok(r) && /^2 people match: Pat Example, 14 Sample Street; Pat Sample, 22 Sample Street\. Ask/.test(r), 'two Pats, so it asks: ' + r);
  r = T.find_person({ name: ' 9 example ' }); expect(ok(r) && /^Found Alex Sample, 9 Example Road\./.test(r), 'one, by address: ' + r);
  for (const x of [{ name: 'Zed' }, { name: '' }, {}, { name: null }]) { r = T.find_person(x); expect(ok(r) && /^No made-up person/.test(r), 'nobody: ' + r); }
  r = T.add_note({ person: 'pat example', note: 'Wants SECRETWORD closer to family' }); expect(ok(r) && /a note of 5 words for Pat Example, 14 Sample Street/.test(r) && !/SECRETWORD/.test(r), 'counted, never repeated: ' + r);
  for (const x of [{ person: 'Pat', note: 'x' }, { person: 'REALNAME', note: 'x' }, { person: 'Pat Example', note: '  ' }]) { r = T.add_note(x); expect(ok(r) && /^Not added/.test(r) && !/REALNAME/.test(r), 'not added: ' + r); }
  r = T.photo_link(); expect(ok(r) && r.includes('https://portal.dunnerstunner.co.nz/ '), 'the link: ' + r);
  expect(logs.length === 11 && logs.every(l => /^tell-claude-test (find_person|add_note|photo_link) kowhai 55$/.test(l)), 'the log holds the tool and the check word only: ' + logs);

  let now = H.ENDS - 1, seen = null, fail = false; const U = 'https://x.supabase.co/functions/v1/tell-claude-test';
  const door = H.makeDoor({ now: () => now, mcp: async q => { if (fail) throw new Error('INNER'); seen = await q.text(); return new Response('in'); } });
  const go = async (m, b, u) => { seen = null; const a = await door(new Request(u || U, { method: m, body: b })); return a.status + ' ' + await a.text(); };
  expect(await go('POST', '{"a":1}') === '200 in' && seen === '{"a":1}', 'a call goes through whole');
  for (const m of ['GET', 'DELETE', 'PUT', 'OPTIONS']) expect(/^405/.test(await go(m)) && seen === null, m + ' is not used');
  expect(/^413/.test(await go('POST', 'x'.repeat(H.MAX_BODY + 1))) && seen === null, 'too long is turned away');
  expect(/^404/.test(await go('POST', '{}', U + '/.well-known/oauth-protected-resource')) && seen === null, 'it never claims to have a sign-in');
  fail = true; expect(await go('POST', '{}') === '500 Something went wrong', 'a fault says nothing about itself'); fail = false;
  now = H.ENDS; expect(/^410/.test(await go('POST', '{}')) && seen === null, 'after the closing date it is shut');

  const src = ['tell_claude_test.ts', 'tell_claude_test_tools.ts'].map(f => fs.readFileSync(F(f), 'utf8')), code = src.join('\n').replace(/^\s*\/\/.*$/gm, '');
  expect(!/Deno\.env|supabase|createClient|shared\.ts|fetch\(["'`]|\.rpc\(|\.from\(/i.test(code), 'no secret, no database and no call out');
  const imps = [...code.matchAll(/from "([^"]+)"/g)].map(m => m[1]); expect(imps.length === 3 && imps.filter(i => i.startsWith('npm:')).every(i => /@\d+\.\d+\.\d+$/.test(i)), 'the two libraries are pinned: ' + imps);
  expect(!/\u2014/.test(src.join('')), 'no em dashes');
  console.log(JSON.stringify({ logs: logs.length, errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] }, null, 1)); process.exit(1); });
