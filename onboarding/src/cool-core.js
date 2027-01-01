// How long owners have to change their mind about an agency agreement, in one place for the pages and the PDF.
// An agreement holds how the listing came about: config.approach, 'invited' or 'unsolicited'. Asked to come and talk about selling: by 5pm on the working day
// after they get their copy, in writing (Real Estate Agents Act 2008, s 130). Not asked: that, and also 5 working days from getting their copy, in writing or
// out loud (Fair Trading Act 1986, s 36M). Before they sign, that longer right has to be on the agreement's front page (s 36L(2)) and told to them out loud
// (s 36L(3)); without both they can cancel at any time. The date itself is the database's, cooling_off_deadline. Nothing here changes an invited agreement's words.
(function (root) {
  const uninvited = c => !!c && c.approach === 'unsolicited';
  const ONE = 'By law you can cancel by 5pm on the working day after you receive your copy, no questions asked.';
  const FIVE = 'By law you can cancel within 5 working days after you receive your copy, no questions asked. Tell us in writing, in person or by phone.';
  // the front page's own notice, or '' when there is nothing to add
  const REACH = 'Tim McGuire, 027 562 7207, tim@mcguire.co.nz';
  const RIGHT = `By law you can cancel this agreement within 5 working days after you receive your copy, for any reason. Tell us in writing, in person or by phone: ${REACH}.`;
  const right = c => uninvited(c) ? RIGHT : '';
  // the plain-English guide with the right period in it: [title, clause, lines] as app.js keeps it, and the same number of parts and lines
  const guide = (G, c) => uninvited(c) ? G.map(g => g[2].includes(ONE) ? [g[0], g[1], g[2].map(x => x === ONE ? FIVE : x)] : g) : G;
  // a summary Tim has written himself (the appraisal's last page): a line of his giving the one day gives way to the five
  const line = (x, c) => uninvited(c) && /\b5\s?pm\b/i.test(String(x)) ? FIVE : x;
  const TOLD = 'I was told when this agreement ends', told = c => uninvited(c) ? `${TOLD}, and that I can cancel within 5 working days after I get my copy` : TOLD;
  // Tim's own reminder, on the page they sign from
  const SAY = 'They can cancel within 5 working days after they get their copy, in writing or just by telling you. The law asks you to say this out loud before they sign, here or on their phones.';
  // two copies of one agreement being put together (flat keys, as two-hands-core.js has them): a tick about cancelling counts only from a side whose words were the ones it
  // ends up with. put is changed in place
  const ticks = (put, ...sides) => [['a:guide', '1'], ['a:acks', '5']].forEach(([k, n]) => { const five = o => uninvited({ approach: (o || {})['c:approach'] });
    if (Array.isArray(put[k]) && put[k].map(String).includes(n) && !sides.some(o => five(o) === five(put) && Array.isArray((o || {})[k]) && o[k].map(String).includes(n))) put[k] = put[k].filter(x => String(x) !== n); });
  const API = { uninvited, ONE, FIVE, RIGHT, right, guide, line, told, ticks, SAY, REACH };
  root.COOL = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
