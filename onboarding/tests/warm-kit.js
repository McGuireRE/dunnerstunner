// 133: the quickest answers to the insulation, heating and windows questions, for tests about something else: each one still empty on the page gets "Not sure" (heating: "No fixed heating").
// Done by clicking, as a person would. Not a test itself.
exports.notSure = p => p.evaluate(() => [...document.querySelectorAll('[data-wm]')].filter(e => !e.querySelector('input[type=hidden]').value).forEach(e => e.querySelector(`[data-wf="a"][value="${e.dataset.wm === 'hHeat' ? 'No fixed heating' : 'Not sure'}"]`).click()));
// one tap on a question: wm('hCeil', 'a', 'Yes')
exports.tap = (p, k, f, v) => p.click(`[data-wm="${k}"] label:has(> input[data-wf="${f}"][value="${v}"])`);
