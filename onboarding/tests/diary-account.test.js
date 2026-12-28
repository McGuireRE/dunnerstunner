// The Diary's guiding questions and accounts (109), against the mock database and a mock of the AI's answers, with made-up people and places
// only. Covers: 40 words or more opens "A few gaps" and 39 does not; the words are already saved by then; answers kept as he typed
// them, any question or all of them skipped, a reload keeping what he had typed; the AI off, failed, or with nothing to ask, each in plain
// words; an account written up from his words, "Not recorded" shown as a gap, a line to check, the personal note never in it; it counts only
// once approved; an edit is a new version and the older ones stay; an approved account is never changed; an account written before a
// correction can't be approved; a newer version from somewhere else never loses his; Home and "To approve" count them; no signal said plainly.
const K = require('./diary-kit.js'), { ID } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const LONG = Array.from({ length: 40 }, (_, i) => 'word' + i).join(' '), SHORT = LONG.split(' ').slice(0, 39).join(' ');
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };
  const get = async (k, id) => (await k.rpc('agent_diary_get', { p_id: id })).data, idOf = async k => (await k.where()).split('/')[1];

  // ── 1. the questions ──
  await part('1', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await k.set({ diaryQuestions: ['When do they want to be moved by?', 'What did they say about <b>price</b>?', 'Did you give them the LIM?'] });
    await go('diary/new?person=' + ID.JO); await k.write(SHORT, 'meeting'); expect(/^diary\/[0-9a-f-]{36}$/.test(await k.where()), '1: 39 words asks nothing: ' + await k.where());
    await go('diary/new?person=' + ID.JO); await k.write(LONG, 'meeting'); expect(/^diary\/[0-9a-f-]{36}\/gaps$/.test(await k.where()) && (await p.$$('[data-dygap]')).length === 3, '1: 40 words opens the questions'); const id = await idOf(k);
    expect((await get(k, id)).words === LONG && !(await k.kept()).length && /Your words are saved\./.test(await text('#dyGaps')), '1: his words were saved first'); expect(/<b>price<\/b>/.test(await text('#dyGaps')) && !(await p.$('#dyGaps b')), '1: a question is shown as text'); await k.shot('gaps'); expect(!(await k.side()), '1: no sideways scroll');
    expect(await p.$$eval('#dyGaps textarea', l => l.every(t => t.labels.length === 1)), '1: each box is labelled by its question');
    await p.fill('#dyA0', 'By winter,\n  "maybe" sooner'); await go(`diary/${id}/gaps`); expect(await p.inputValue('#dyA0') === 'By winter,\n  "maybe" sooner', '1: a reload keeps what he typed'); await p.click('[data-dyskip="1"]'); await p.dblclick('#dyDone'); await wait(1000);
    let e = await get(k, id); expect(e.answers.length === 3 && e.answers[0].answer === 'By winter,\n  "maybe" sooner' && !e.answers[1].answer && !e.answers[2].answer && e.words === LONG, '1: his answers as he typed them, the rest skipped, once: ' + JSON.stringify(e.answers.map(a => a.answer)));
    expect(/By winter/.test(await text('#dyAns')) && /2 questions skipped/.test(await text('#dyAns')), '1: and they show on the entry');
    await go(`diary/${id}/gaps`); await p.fill('#dyA0', 'x'); k.asked.length = 0; await p.click('#dySkipAll'); await wait(900); expect(k.asked.length === 1 && !(await get(k, id)).answers.slice(3).some(a => a.answer), '1: Skip all asks when something is typed, and keeps none of it');
    // the AI off, failed, nothing to ask, no signal: his words stand, in plain words
    for (const [md, say] of [['off', /isn't switched on yet/], ['fail', /didn't answer this time\. Your words are safe/]]) { await k.set({ diaryAi: md }); await go(`diary/${id}/gaps`); expect(await k.where() === 'diary/' + id && say.test(await text('#dySayBox')), `1: the AI ${md}: ` + await text('#dySayBox')); }
    await k.set({ diaryAi: null, diaryQuestions: [] }); await go(`diary/${id}/gaps`); expect(/Nothing stood out as missing/.test(await text('#dySayBox')), '1: nothing to ask: ' + await text('#dySayBox')); await k.set({ diaryAiDelay: '4000', diaryQuestions: ['Late?'] }); await go(`diary/${id}/gaps`, 800); await p.click('#dyGapOut'); await wait(4500); expect(await k.where() === 'diary/' + id && !(await p.$('#dyGaps')), '1: he can leave while it reads, and it doesn\'t pull him back');
    await k.ctx.close();
  });

  // ── 2. the account ──
  await part('2', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await k.set({ diaryAccount: { body: 'Jo said she may sell in autumn.', gaps: ['what I said about the tenancy', 'The time was not recorded'], flags: [{ kind: 'word', text: '"autumn" is not in your words', find: 'autumn' }] } });
    await go('diary/new?person=' + ID.JO); await k.write('Jo may sell. Her sister is unwell.', 'call'); const id = await idOf(k); await p.click('#dyPers summary'); await p.fill('#dyPersT', 'Her sister is unwell.'); await p.click('#dyPersGo'); await wait(900);
    await p.click('#dyWrite'); await wait(1500); expect(await k.where() === `diary/${id}/account`, '2: written up'); out.acc = await text('#dyAcc'); expect(/Not approved/.test(out.acc) && /Tidied from your words only Jo said she may sell in autumn\./.test(out.acc) && /Not recorded: what I said about the tenancy/.test(out.acc) && /The time was not recorded/.test(out.acc) && !/Not recorded: The time/.test(out.acc), '2: the account and its gaps: ' + out.acc);
    expect(/"autumn" is not in your words/.test(await text('#dyFlags')) && /Your words Jo may sell\./.test(out.acc) && !/unwell/.test(await text('#dyBodyBox')), '2: a line to check, and his own words beside it'); await k.shot('account'); expect(!(await k.side()), '2: no sideways scroll');
    let e = await get(k, id); expect(e.to_approve && !e.approved_at && e.versions.length === 1 && e.versions[0].made_by === 'ai', '2: it doesn\'t count yet');
    await go('', 1800); expect(/1 diary account to approve/.test(await text('#pNeeds')), '2: Home says so'); await go('diary'); expect(/To approve 1/.test(await text('[data-dyf="to_approve"]')), '2: and the Diary counts it'); await p.click('[data-dyf="to_approve"]'); await wait(); expect((await p.$$('#dyList li')).length === 1 && /Account to approve/.test(await text('#dyList')), '2: To approve');
    // an edit is a new version; an unsaved one survives a reload
    await go(`diary/${id}/account`); await p.click('#dyEdit'); await wait(); await p.fill('#dyBody', 'Jo said she may sell.'); await go(`diary/${id}/account`); expect(await p.inputValue('#dyBody') === 'Jo said she may sell.', '2: a reload keeps his edit'); await p.click('#dyEditSave'); await wait(900);
    e = await get(k, id); expect(e.versions.length === 2 && e.versions[0].made_by === 'tim' && e.versions[0].body === 'Jo said she may sell.' && !e.versions[0].approved_at && e.versions[1].body === 'Jo said she may sell in autumn.', '2: his version is a new one, the AI\'s stays'); expect(/Your own version/.test(await text('#dyBodyBox')) && /Earlier versions 1/.test(await text('#dyOld')), '2: and it says whose');
    await p.dblclick('#dyApprove'); await wait(900); e = await get(k, id); expect(!!e.versions[0].approved_at && !e.to_approve && /Approved/.test(await text('#dyAcc .p-head')) && !(await p.$('#dyApprove')), '2: approved'); await go('people/' + ID.JO, 1800); expect(/Account approved/.test(await text('#ppDiary')), '2: and says so on her page');
    // after a correction the next account must be written again
    const was = JSON.stringify(e.versions[0]); await go(`diary/${id}/account`); await p.click('#dyWrite'); await wait(1500); expect((await get(k, id)).versions.length === 3, '2: written up again'); await go('diary/new?corrects=' + id); await p.fill('#dyWords', 'It was her brother.'); await p.click('#dySave'); await wait(1200); await go(`diary/${id}/account`);
    expect(/can't be approved as it is/.test(await text('#dyStale')) && !(await p.$('#dyApprove')) && /It was her brother/.test(await text('#dyAcc')), '2: an account from before a correction can\'t be approved'); e = await get(k, id); const no = await k.rpc('agent_diary_account_approve', { p_account: e.versions[0].id }); expect(/added to this entry, or changed it, since/.test(no.err || ''), '2: nor behind the page: ' + no.err);
    expect(JSON.stringify(Object.assign({}, e.versions.find(v => v.version === 2), { stale: false })) === was, '2: the approved one hasn\'t changed'); await p.click('#dyWrite'); await wait(1500); await p.click('#dyApprove'); await wait(900); e = await get(k, id); expect(e.versions.length === 4 && !!e.versions[0].approved_at && e.words === 'Jo may sell. Her sister is unwell.', '2: written again, then approved; his words never changed');
    // approved, then corrected again: it says so, and "It still stands" is a new version of the same words that can be approved
    await go('diary/new?corrects=' + id); await p.fill('#dyWords', 'Her cousin rang too.'); await p.click('#dySave'); await wait(1200); await go('diary/' + id); expect(/added to this entry, or changed it, since the account was approved/.test(await text('#dyApStale')), '2: approved, then added to: the entry says so');
    const body = (await get(k, id)).versions[0].body; await go(`diary/${id}/account`); expect(!(await p.$('#dyReadBoth')), '2: nothing to read twice on an approved one'); await p.click('#dyStands'); await wait(900); e = await get(k, id);
    expect(e.versions.length === 5 && e.versions[0].body === body && !e.versions[0].stale && !e.versions[0].approved_at && !!e.versions[1].approved_at && /Read it beside your words/.test(await text('#dyReadBoth')), '2: "It still stands" is a new version, not approved by itself: ' + e.versions.length);
    await p.click('#dyApprove'); await wait(900); e = await get(k, id); expect(!!e.versions[0].approved_at && !e.approved_stale, '2: and then approved'); await go('diary/' + id); expect(!(await p.$('#dyApStale')), '2: and no longer out of date'); await go(`diary/${id}/account`);
    // a newer version from somewhere else while he edits
    await p.click('#dyEdit'); await wait(); await p.fill('#dyBody', 'My careful words'); await p.evaluate(async ([id, v, h]) => window.supabase.createClient('x', 'y').rpc('agent_diary_account_edit', { p_id: id, p_from: v, p_body: 'From the laptop', p_basis: h }), [id, e.versions[0].id, e.basis]); await p.click('#dyEditSave'); await wait(900);
    expect(await p.inputValue('#dyBody') === 'My careful words' && /newer version/.test(await text('#dyMoved')) && /From the laptop/.test(await text('#dyBodyBox')), '2: his is still there, beside the newer one'); await p.click('#dyEditSave'); await wait(900); e = await get(k, id); out.after = e.versions.slice(0, 2).map(v => v.body);
    expect((await p.$('#dyBody')) ? await p.inputValue('#dyBody') === 'My careful words' : e.versions[0].body === 'My careful words' && e.versions[1].body === 'From the laptop', '2: and saves on top of it, nothing lost: ' + JSON.stringify(out.after));
    await k.ctx.close();
  });

  // ── 3. the AI not answering, and no signal ──
  await part('3', async () => {
    const k = await K.kit(b, errs, { scheme: 'dark' }), { p, wait, text, go } = k; await k.signIn(); await go('diary/new?person=' + ID.JO); await k.write('A short talk', 'call'); const id = await idOf(k);
    for (const [md, say] of [['off', /isn't switched on yet/], ['fail', /didn't answer this time/], ['changed', /changed while it was being written up/]]) { await k.set({ diaryAi: md }); await p.click('#dyWrite'); await wait(700); expect(say.test(await text('#dyEntry')) && !(await get(k, id)).versions.length, `3: the AI ${md}, said plainly`); }
    await k.set({ diaryAi: null }); await k.signal(false); await p.click('#dyWrite'); await wait(700); expect(/The AI needs signal\. Your words are safe/.test(await text('#dyEntry')), '3: no signal: ' + await text('#bn-dyWrite')); await k.signal(true);
    await k.set({ diaryAccount: { body: 'Dark.', gaps: ['the time'], flags: [{ kind: 'say', text: 'a line', find: 'a line' }] } }); await go('diary/' + id); await p.click('#dyWrite'); await wait(1500); await k.shot('account'); expect(!(await k.side()), '3: dark: no sideways scroll'); await k.ctx.close();
  });

  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
