// One search bar (114), against the mock database, with made-up people and places only: Home's bar, what stands in place of the rest and what
// comes back when it is cleared (nothing read again); a result and its lines, "and n more", chips, order; lawyers, letters and sales opening with
// the search typed in; words kept on coming back, and never in the address, history or storage; an older answer never over a newer one; a
// failure with Try again; no signal; nothing found; the magnifier on every other page, only this person or home, private notes folded, Escape
// and Back; hidden on a page somebody else sees, with Buyer-safe on, and at the lock; HTML in his notes never read as HTML; 390 and 1280 px,
// light and dark, 44 px targets, no sideways scroll.
const { K, ID, X, seed } = require('./search-seed.js');
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const small = (p, s) => p.$$eval(s, l => l.filter(e => e.getClientRects().length).map(e => [e.id || e.textContent.trim().slice(0, 30), Math.round(e.getBoundingClientRect().height)]).filter(x => x[1] < 44));
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { if (process.env.ONLY && !process.env.ONLY.split(',').includes(n)) return; try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 400)); } };
  const calls = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockRpcCalls') || '[]')), find = async (k, q, ms) => { await k.p.fill('#srQ', q); await k.wait(ms || 700); };

  await part('home', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed()); await go('');
    expect(!(await p.$('#dyQ')) && (await p.$$('#pHome input[type="search"]')).length === 1, 'home: one bar, the diary\'s box gone'); expect((await p.$$('[data-dyf]')).length === 4, 'home: the diary\'s buttons stay');
    expect(await p.evaluate(() => { const a = document.querySelector('#srQ').getBoundingClientRect(), t = document.querySelector('.ph-tiles').getBoundingClientRect(); return a.bottom <= t.top; }), 'home: above the tiles'); expect(!(await p.isVisible('#hdrFind')), 'home: no magnifier beside the bar');
    expect(await p.evaluate(() => { const i = document.querySelector('#srQ'); return i.type === 'search' && 'nodirty' in i.dataset && parseFloat(getComputedStyle(i).fontSize) >= 16 && i.maxLength === 200 && !!document.querySelector('label[for="srQ"]'); }), 'home: the box itself');
    await p.evaluate(() => { document.querySelector('.ph-tiles').__same = 1; document.querySelector('#dyList').__same = 1; }); await k.set({ mockRpcLog: '1', mockRpcCalls: '[]' });
    await find(k, 'h'); expect(await p.isVisible('.ph-tiles') && !(await calls(p)).includes('agent_search'), 'home: one letter looks for nothing');
    await p.type('#srQ', 'eat pump', { delay: 30 }); await wait(700); expect((await calls(p)).filter(x => x === 'agent_search').length === 1, 'home: asked once, after the typing: ' + (await calls(p)));
    expect(!(await p.isVisible('.ph-tiles')) && !(await p.isVisible('#dyPage')) && !(await p.isVisible('#d-needs')), 'home: results stand in place of the rest');
    out.all = await text('[data-srres]'); expect(/Properties/.test(out.all) && /People/.test(out.all) && /Not on a profile yet/.test(out.all) && /Also in Sales library 3/.test(out.all), 'home: the groups: ' + out.all);
    const h12 = `[data-srhit="h${ID.P12}"]`; expect((await p.$$(h12 + ' > .ln')).length === 4 && /and \d more/.test(await text(h12)), 'home: three lines and "more"'); expect(/Owns 12 Example Street/.test(await text(`[data-srhit="p${ID.JO}"]`)), 'home: what a person is');
    expect(/Diary, in person with Jo Sample · /.test(await text(h12)) && (await p.$$(h12 + ' mark')).length >= 4, 'home: says where, and marks the words'); expect(/^Found /.test(await text('[data-srsay]')), 'home: said to a screen reader: ' + await text('[data-srsay]'));
    expect(!/Zebra/.test(out.all), 'home: nothing kept apart'); expect((await small(p, '#srHome button, #srHome a')).length === 0, 'home: 44 px: ' + JSON.stringify(await small(p, '#srHome button, #srHome a'))); expect(!(await k.side()), 'home: no sideways scroll');
    await p.click(h12 + ' [data-srmore]'); await wait(200); out.more = await text(h12); expect(/&/.test(out.more) && /<i>sun<\/i>/.test(out.more) && /Room by room, Bedroom 2/.test(out.more) && !(await p.$(h12 + ' .ln i')), 'home: all of them, in place, and HTML is only words: ' + out.more); expect(/your pricing notes/.test(out.more), 'home: everything: pricing notes show as any other line');
    await p.click('[data-srchip="p"]'); await wait(200); expect(!(await p.$(h12)) && !!(await p.$(`[data-srhit="p${ID.JO}"]`)) && !/Also in/.test(await text('[data-srres]')), 'home: a chip narrows to one group'); await p.click('[data-srchip="all"]');
    // a line opens the thing itself, and he comes back to what he searched for
    await p.click(`${h12} a.ln[data-plink="diary/${X.D1}"]`); await wait(900); expect(await k.where() === 'diary/' + X.D1, 'home: a line opens its entry: ' + await k.where());
    const kept = await p.evaluate(() => JSON.stringify([location.href, history.state, { ...localStorage, mockdb: '', mockRpcCalls: '' }, { ...sessionStorage }])); expect(!/heat/i.test(kept), 'home: his words are kept nowhere');
    await p.goBack(); await wait(900); expect(await k.where() === '' && await p.inputValue('#srQ') === 'heat pump' && !!(await p.$(h12)) && /Room by room/.test(await text(h12)), 'home: back: the words and what was found, still open');
    await p.click(`[data-srhit="p${ID.JO}"] .who`); await wait(1200); expect(await k.where() === 'people/' + ID.JO, 'home: the top opens the profile'); await p.goBack(); await wait(900);
    // cleared: Home as it was, nothing read again
    await k.set({ mockRpcCalls: '[]' }); await p.click('[data-srx]'); await wait(700); expect(await p.isVisible('.ph-tiles') && await p.inputValue('#srQ') === '' && (await calls(p)).length === 0, 'home: cleared, and nothing read: ' + await calls(p));
    await find(k, 'heat'); await p.press('#srQ', 'Escape'); await wait(300); expect(await p.isVisible('.ph-tiles'), 'home: Escape clears it'); await find(k, 'heat'); await p.click('#pNav a[data-plink=""]'); await wait(900); expect(await p.inputValue('#srQ') === '' && await p.isVisible('.ph-tiles'), 'home: a tap on Home starts again');
    // a name first; a street either way; a phone
    await find(k, '12 example st'); expect((await p.$eval('[data-srres] h3', e => e.textContent)).startsWith('Properties') && await p.$eval('[data-srres] .hit', e => e.dataset.srhit) === 'h' + ID.P12, 'home: an address first'); await find(k, 'jo sample'); expect((await p.$eval('[data-srres] h3', e => e.textContent)).startsWith('People'), 'home: the group with the name goes first');
    await find(k, '0215550147'); expect(/Mobile 021 555 0147/.test(await text('[data-srres]')) && await p.$eval('[data-srres] .ln mark', e => e.textContent) === '021 555 0147', 'home: a phone however it is spaced');
    await find(k, 'ari <b>'); expect(!(await p.$('[data-srres] .who b b')) && /Ari <b>Example<\/b>/.test(await text('[data-srres]')), 'home: a name is only words'); await k.ctx.close();
  });

  await part('others', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed()); await go('');
    await find(k, 'placeholder'); expect(/Lawyers and agents 2/.test(await text('[data-srres]')) && /Lawyer · Imaginary Law/.test(await text('[data-srres]')), 'others: lawyers: ' + await text('[data-srres]'));
    await p.click(`[data-srlaw="lawyers:${X.LAW2}"]`); await wait(1200); expect(await k.where() === `people/professionals/lawyer/${X.LAW2}` && /Riley Placeholder/.test(await text('.pf-ht')) && /Imaginary Law/.test(await text('#ppPros')), 'others: the lawyer, on their page (115): ' + await k.where());
    await p.goBack(); await wait(900); expect(await p.inputValue('#srQ') === 'placeholder', 'others: and back'); await find(k, 'heat pump'); await p.click('[data-sralso="sales"]'); await wait(1500); expect(await k.where() === 'appraisals/sales' && await p.inputValue('#slQ') === 'heat pump', 'others: the Sales library with the words in it');
    await p.goBack(); await wait(900); await find(k, 'zzznothing'); expect(/Nothing found for “zzznothing”\. Try fewer words/.test(await text('[data-srres]')) && await text('[data-srsay]') === 'Nothing found.', 'others: nothing found: ' + await text('[data-srres]'));
    await k.rpc('agent_outreach_file', { p_batch: { format: 'mre.outreach/1', batch: 'sample-1', name: 'Sample letters', kind: 'letter', suburb: 'Letterville', rows: [{ address: '1 Sample Road', names: 'Casey Invented' }, { address: '2 Sample Road', names: 'Sam Invented' }] } });
    await find(k, 'letterville'); expect(/Letters and flyers 2/.test(await text('[data-srres]')), 'others: letters counted: ' + await text('[data-srres]')); await p.click('[data-sralso="letters"]'); await wait(1500); expect(await k.where() === 'prospecting/outreach' && await p.inputValue('#prQ') === 'letterville' && /1 Sample Road/.test(await text('#prFound')), 'others: Prospecting with the words in it: ' + await text('#prFound')); await k.ctx.close();
  });

  await part('late', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed()); await go('');
    await k.set({ mockSlowRpc: { agent_search: 1500 } }); await p.fill('#srQ', 'grandchildren'); await wait(450); expect(/Searching\.\.\./.test(await text('[data-srres]')), 'late: says it is looking'); await k.set({ mockSlowRpc: null }); await p.fill('#srQ', 'parking'); await wait(2200);
    expect(/parking/.test(await text('[data-srres]')) && !/grandchildren/.test(await text('[data-srres]')), 'late: an older answer never lands over a newer one');
    await k.set({ mockFaultRpc: 'agent_search' }); await find(k, 'garden'); expect(/That search didn't work\./.test(await text('[data-srres]')) && !!(await p.$('[data-sragain]')), 'late: a failure says so'); await k.set({ mockFaultRpc: null }); await p.click('[data-sragain]'); await wait(600); expect(/garden/.test(await text('[data-srres]')) && !/didn't work/.test(await text('[data-srres]')), 'late: Try again');
    await k.set({ mockFailRpc: 'agent_search' }); await find(k, 'lounge'); expect(/Searching needs signal\./.test(await text('[data-srres]')) && !!(await p.$('[data-sragain]')), 'late: the signal dropped'); await k.set({ mockFailRpc: null }); await p.evaluate(() => window.dispatchEvent(new Event('online'))); await wait(900); expect(/lounge/.test(await text('[data-srres]')) && !/needs signal/.test(await text('[data-srres]')), 'late: looks by itself when it is back'); await k.ctx.close();
  });

  await part('signal', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed()); await go(''); await k.signal(false); await go('diary/new'); await k.write('The heat pump rattles in the hall', 'call', []); await go('');
    await find(k, 'heat pump'); out.off = await text('[data-srres]'); expect(/Searching needs signal\./.test(out.off) && /Waiting on this phone/.test(out.off) && /Diary note, not sent yet/.test(out.off) && /rattles/.test(out.off) && !/kitchen table/.test(out.off), 'signal: none: ' + out.off);
    await k.signal(true); await wait(1800); out.on = await text('[data-srres]'); expect(await p.inputValue('#srQ') === 'heat pump' && /Properties/.test(out.on) && !/needs signal/.test(out.on), 'signal: back: his words, and it looked by itself: ' + out.on.slice(0, 200)); await wait(3500); expect(/rattles/.test(await text('[data-srres]')) && !/not sent yet/.test(await text('[data-srres]')), 'signal: the note sent is found with the rest'); await k.ctx.close();
  });

  await part('over', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed()); const type = async q => { await p.fill('#srQ2', q); await wait(700); };
    for (const at of ['properties', 'people', 'prospecting', 'appraisals', 'settings/security', 'directory', 'diary/new']) { await go(at, 900); expect(await p.isVisible('#hdrFind'), 'over: the magnifier on ' + at); expect(!(await k.side()), 'over: no sideways scroll on ' + at); }
    expect((await small(p, '#hdrFind')).length === 0, 'over: 44 px'); await go('people'); await p.click('#hdrFind'); await wait(300); expect(await p.evaluate(() => document.activeElement.id) === 'srQ2' && !(await p.$('.only')), 'over: from a list, everything, ready to type'); await type('heat pump'); expect(/12 Example Street/.test(await text('#srOver')), 'over: finds');
    await p.keyboard.press('Escape'); await wait(400); expect(!(await p.$('#srOver')) && await k.where() === 'people', 'over: Escape closes it, on the same page'); await p.click('#hdrFind'); await wait(400); expect(await p.inputValue('#srQ2') === 'heat pump' && !!(await p.$('#srOver .hit')), 'over: his words are still there'); await p.goBack(); await wait(500); expect(!(await p.$('#srOver')) && await k.where() === 'people', 'over: so does Back');
    // only this home: nobody else's name, the pricing note folded, and its words nowhere on the page until he taps
    await go('properties/' + ID.P12, 1500); await p.click('#hdrFind'); await wait(300); expect(/Searching only this home/.test(await text('.only')), 'over: only this home'); await type('heat pump'); out.home = await text('#srOver');
    expect(!/Ari/.test(out.home) && !/People/.test(out.home) && !/Also in/.test(out.home) && /1 private note Tap to show it, when nobody is looking/.test(out.home), 'over: ' + out.home); expect(!(await p.evaluate(() => document.documentElement.outerHTML.includes('Secretpricing'))), 'over: its words are not on the page'); expect(!(await k.side()), 'over: no sideways scroll'); expect((await small(p, '#srOver button, #srOver a')).length === 0, 'over: 44 px inside: ' + JSON.stringify(await small(p, '#srOver button, #srOver a')));
    await type('secretpricing'); expect(/1 private note/.test(await text('#srOver')) && !/Added a little/.test(await text('#srOver')), 'over: found, and still folded'); await p.click('[data-srshow]'); await wait(200); expect(/Added a little/.test(await text('#srOver')), 'over: shown on a tap'); await type('heat pump'); expect(/1 private note/.test(await text('#srOver')), 'over: folded again for other words');
    await p.click('[data-srall]'); await wait(700); expect(/Searching everything/.test(await text('.only')) && /Ari/.test(await text('#srOver')), 'over: Search everything'); await p.click('[data-srdone]'); await wait(400); await p.click('#hdrFind'); await wait(700); expect(/only this home/.test(await text('.only')) && !/Ari/.test(await text('#srOver')), 'over: and only this home again next time');
    await p.click(`#srOver a.ln[data-plink="diary/${X.D1}"]`); await wait(1200); expect(await k.where() === 'diary/' + X.D1 && !(await p.$('#srOver')) && !(await p.evaluate(() => document.querySelector('main').inert)), 'over: a line opens, and the cover is gone: ' + await k.where()); await p.goBack(); await wait(1200); expect(await k.where() === 'properties/' + ID.P12, 'over: Back is the page he was on: ' + await k.where());
    await go('people/' + ID.ARI, 1500); await p.click('#hdrFind'); await wait(300); expect(/only this person/.test(await text('.only')) && await p.inputValue('#srQ2') === '', 'over: another page starts clean'); await type('parking'); expect(/off-street parking/.test(await text('#srOver')), 'over: this person\'s'); await p.keyboard.press('Escape'); await k.ctx.close();
  });

  await part('private', async () => {
    const s = seed(), at = new Date().toISOString(), k = await K.kit(b, errs), { p, wait, text, go } = k, about = [{ kind: 'property', id: ID.P12 }, { kind: 'person', id: ID.JO }], note = (id, words, state) => ({ id, kind: 'note', state, at, words, about, made: {}, detail: {} });
    s.claude = { conn: { on_at: at }, filings: [note('CN1', 'They mentioned a marmalade cat over tea', 'in'), note('CN2', 'Marmalade taken back', 'undone')], codes: [] };
    s.qa_answers = [{ id: 'QH', question_key: 'client_heart', property_id: ID.P12, value: 'Marmalade Hearttalk worry', source: 'first_visit', source_ref: X.FV, answered_at: at }];
    s.property_notes = [{ id: 'PN1', prop_key: '12 example st|testville', audience: 'private', body: 'Marmalade Onlymine', created_at: at }, { id: 'PN2', prop_key: '12 example st|testville', audience: 'prospects', body: 'Marmalade Forprospects', created_at: at }];
    await k.signIn(s); await go(''); await find(k, 'marmalade'); const h = `[data-srhit="h${ID.P12}"]`; if (await p.$(h + ' [data-srmore]')) { await p.click(h + ' [data-srmore]'); await wait(200); } out.claude = await text(h);
    expect(/Your note, filed by Claude/.test(out.claude) && /marmalade cat/.test(out.claude) && /Hearttalk/.test(out.claude) && /Onlymine/.test(out.claude), 'private: on Home, everything: ' + out.claude); expect(!/taken back/.test(await text('[data-srres]')), 'private: a note taken back is not found'); expect(/marmalade cat/.test(await text(`[data-srhit="p${ID.JO}"]`)), 'private: Claude\'s note under the person too');
    await go('properties/' + ID.P12, 1500); await p.click('#hdrFind'); await wait(300); await p.fill('#srQ2', 'marmalade'); await wait(700); out.folded = await text('#srOver');
    expect(/2 private notes/.test(out.folded) && /marmalade cat/.test(out.folded) && /Forprospects/.test(out.folded) && !/Hearttalk|Onlymine/.test(out.folded), 'private: only this home: two folded: ' + out.folded); await p.click('[data-srshow]'); await wait(200); expect(/Hearttalk/.test(await text('#srOver')) && /Onlymine/.test(await text('#srOver')), 'private: shown on a tap');
    for (const [n, f] of [['the clear button', () => p.click('#srOver [data-srx]')], ['emptied', () => p.fill('#srQ2', '')]]) { await f(); await wait(300); await p.fill('#srQ2', 'marmalade'); await wait(700); expect(/2 private notes/.test(await text('#srOver')) && !/Hearttalk|Onlymine/.test(await text('#srOver')), 'private: folded again after ' + n); await p.click('[data-srshow]'); await wait(200); } await k.ctx.close();
  });

  await part('never', async () => {
    const k = await K.kit(b, errs), { p, wait, go } = k; await k.signIn(seed());
    // a page a client is looking at: Show the campaign, presenting, and in person all take the header's own buttons away with this one
    await go('people'); await p.evaluate(() => document.body.classList.remove('acct-on')); expect(!(await p.isVisible('#hdrFind')), 'never: gone with his own buttons'); await p.reload(); await wait(1200); expect(await p.isVisible('#hdrFind'), 'never: and back');
    await go('appraisals/' + X.AP, 1500); await p.evaluate(() => document.body.classList.add('apv-present')); await p.evaluate(() => document.querySelector('main').appendChild(document.createElement('i'))); await wait(300); expect(!(await p.isVisible('#hdrFind')), 'never: while presenting');
    await go('', 900); await find(k, 'heat pump'); await p.click('#acctBtn'); await p.click('#acctOut'); await wait(1500); expect(!(await p.$('#srQ')) && !/heat pump/i.test(await p.evaluate(() => document.body.innerText)) && !(await p.isVisible('#hdrFind')), 'never: signed out: no words, no results, no magnifier');
    await k.as(K.AGENT); await go('', 1200); expect(await p.inputValue('#srQ') === '', 'never: and none after signing in again'); await k.ctx.close();
  });

  await part('buyer', async () => {
    const k = await K.kit(b, errs), { p, wait, go } = k; await k.signIn(seed()); await go('leads/near/' + ID.P12, 2500); expect(!!(await p.$('[data-pmsafe][aria-checked="true"]')), 'buyer: What\'s nearby, Buyer-safe on'); expect(!(await p.isVisible('#hdrFind')), 'buyer: no magnifier while it is');
    await p.click('[data-pmsafe]'); await wait(400); expect(await p.isVisible('#hdrFind'), 'buyer: back with it off'); await p.click('[data-pmsafe]'); await wait(400); expect(!(await p.isVisible('#hdrFind')), 'buyer: and gone again'); await k.ctx.close();
  });

  for (const scheme of ['light', 'dark']) await part('wide-' + scheme, async () => {
    const k = await K.kit(b, errs, { scheme }), { p, wait, go } = k; await k.signIn(seed()); await p.setViewportSize({ width: 1280, height: 900 }); await go(''); await find(k, 'heat pump');
    expect(await p.evaluate(() => { const c = [...document.querySelectorAll('.sr-bar .two > div')].map(e => e.getBoundingClientRect()); return c.length === 2 && c[0].right <= c[1].left; }), scheme + ': two columns on a laptop'); expect(!(await k.side()), scheme + ': no sideways scroll');
    const lum = c => { const v = c.match(/[\d.]+/g).slice(0, 3).map(x => { x /= 255; return x <= .03928 ? x / 12.92 : ((x + .055) / 1.055) ** 2.4; }); return .2126 * v[0] + .7152 * v[1] + .0722 * v[2]; }, con = (x, y) => { const [m, n] = [lum(x), lum(y)].sort((a, b) => b - a); return (m + .05) / (n + .05); };
    const c = await p.$eval('.sr-bar mark', e => [getComputedStyle(e).color, getComputedStyle(e).backgroundColor]); expect(con(...c) >= 4.5, scheme + ': marked words can be read: ' + con(...c).toFixed(1)); await k.ctx.close();
  });
  await b.close(); console.log(JSON.stringify({ ...out, errs }, null, 1));
})();
