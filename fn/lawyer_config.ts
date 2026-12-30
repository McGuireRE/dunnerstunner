// What a vendor's lawyer is given of an agreement's set-up (config) by lawyer-view: the parts that print on the agreement, named one by one,
// and nothing else. A new schedule on the agreement must be added here, or the lawyer reads the agreement online without it.
export function lawyerConfig(c: any): Record<string, unknown> {
  c = c || {};
  return { appr: c.appr, ask: c.ask, askBasis: c.askBasis, flat: c.flat, thr: c.thr, pct: c.pct, aboveType: c.aboveType, aboveAmt: c.aboveAmt, pkg: c.pkg, custom: c.custom, lim: c.lim, limOn: c.limOn, admin: c.admin, adminOn: c.adminOn, start: c.start, method: c.method, methodDate: c.methodDate, owners: c.owners, title: c.title, approach: c.approach, campaign: c.campaign ? { snapshot: c.campaign.snapshot } : null, schedule: c.schedule || null,
    ...Object.fromEntries(["thr2", "pct2", "min"].filter((k) => c[k]).map((k) => [k, c[k]])),   // 119: a second rate and a minimum, where there is one
    ...(c.mdev ? { mdev: c.mdev } : {}) };   // 085: Schedule 8, marketing development (no key at all on an agreement without it)
}
