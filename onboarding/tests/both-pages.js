// The appraisal is two pages from look 16 (118), and the screen shows one at a time. Tests written when it was one long page, about something else on it,
// use this to have both open at once. Turning the page itself is tested in appraisal-plan.test.js.
//   require('./both-pages.js')(ctx)      ctx: Playwright's browser context, before its first page
const CSS = '.apv-doc[data-on] .apv-page { display: block !important; } .apv-doc[data-on] .apv-chip { display: inline-flex !important; } .apv-doc[data-priced][data-on="1"] .apv-docs { display: block !important; }';
module.exports = ctx => ctx.addInitScript(css => { const add = () => { const s = document.createElement('style'); s.id = 'bothPages'; s.textContent = css; document.head.appendChild(s); }; if (document.head) add(); else document.addEventListener('DOMContentLoaded', add); }, CSS);
