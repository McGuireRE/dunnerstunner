// The written appraisal an agency agreement names (Tim, 1 January 2027: "it gets inserted into the signed AA. it is evidence"), in one place for the pages, the emails and the PDF.
// An agreement holds the permanent link of one sent version (config.apprUrl, clause 23.1) and, since 135, the day it was sent (config.apprOn, put there by the database). An
// agreement from before 135 has no day, and anything made from it reads exactly as it did.
(function (root) {
  const RE = /^https:\/\/packages\.dunnerstunner\.co\.nz\/onboarding\/\?appraisal=[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}&v=([1-9][0-9]{0,3})$/;
  const M = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  const link = c => c && c.appr !== 'pending' && typeof c.apprUrl === 'string' && RE.test(c.apprUrl) ? c.apprUrl : '';
  const day = d => { const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(d || '')); return m && M[m[2] - 1] ? `${+m[3]} ${M[m[2] - 1]} ${m[1]}` : ''; };
  // "Version 2, sent 3 January 2027", or '' when it isn't one of ours or has no day beside it
  const words = c => { const l = link(c), d = l && day(c.apprOn); return d ? `Version ${RE.exec(l)[1]}, sent ${d}` : ''; };
  // the same with its address, for what is sealed with a signature
  const full = c => words(c) ? `${words(c)}: ${link(c)}` : '';
  const API = { RE, link, day, words, full };
  root.EVID = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
