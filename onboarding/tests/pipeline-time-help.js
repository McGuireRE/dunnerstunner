// 108: what the timeline tests share (pipeline-time, pipeline-time-home): pipeline-help's invented world, with dated timelines and homes tied
// together. The streets, people and dates are made up. Not a test itself.
const H = require('./pipeline-help.js'); const { ago, day, step } = H;
const STAGES = [1, 2, 3, 4, 5, 6, 7, 8, 9];
// one home's timeline: st { stage: [start, end, confirmed] } in days from today
const line = (pid, stage, st, more) => ({ t: Object.assign({ id: 'T' + pid, property_id: pid, cycle: 1, stage, stage_at: ago(5), target_kind: 'none', target_date: null, open_ended: false, template_key: 'residential', segments: [], snoozed: null, closed_at: null, created_at: ago(40), updated_at: ago(5), created_by: '' }, more),
  s: STAGES.map(n => { const x = st[n] || []; return { timeline_id: 'T' + pid, stage: n, starts_on: x[0] == null ? null : day(x[0]), ends_on: x[1] == null ? null : day(x[1]), start_confirmed: !!x[2], end_confirmed: !!x[2], note: '', hidden: false, updated_at: ago(5) }; }) });
const stp = (id, pid, stage, title, d, x) => Object.assign({ id, timeline_id: 'T' + pid, stage, title, on_date: d == null ? null : day(d), at_time: '', done_at: null, done_by: null, hidden: false, segment: null, tpl_day: null, tpl_from: null, edited: false, after_campaign: false, position: 0, created_at: ago(9), updated_at: ago(9), created_by: '' }, x);
const seed = () => { const s = H.seed(), ls = [
    line('R1', 2, { 1: [-40, -20, true], 2: [-20, 35], 3: [35, 45], 4: [45, 60], 5: [60, 88] }), line('P1', 3, { 1: [-90, -30, true], 2: [-30, -15, true], 3: [-15, 9, true], 4: [9, 30], 5: [30, 58], 7: [62, 76], 8: [76, 118] }, { target_kind: 'sold', target_date: day(80) }),
    line('P2', 4, { 1: [-60, -30, true], 3: [-30, -10, true], 4: [-10, 12, true], 5: [12, 40, true] }), line('R2', 2, { 1: [-5, -2, true], 2: [-2, null, true] }, { open_ended: true, template_key: null })];
  s.property_timelines = ls.map(x => x.t); s.timeline_stages = ls.flatMap(x => x.s);
  s.timeline_steps = [stp('S1', 'P1', 5, 'First open home', 33, { at_time: '11am' }), stp('S2', 'P1', 4, 'Photos booked', 20), stp('S3', 'P1', 3, 'Appraisal sent', -8, { done_at: ago(8) }), stp('S4', 'P2', 5, 'Goes live online', 12), stp('S5', 'P1', 3, 'Ask for the title', -4)];
  s.crm_property_links.push({ id: 'O2', contact_id: 'C1', property_id: 'R1', role: 'owner', is_current: true, source: 'lead', created_at: ago(40) }, { id: 'O3', contact_id: 'C3', property_id: 'P2', role: 'owner', is_current: true, source: 'property_people', created_at: ago(30) }, { id: 'I2', contact_id: 'C1', property_id: 'P2', role: 'viewing', is_current: true, started_on: day(-6), source: 'tim', created_at: ago(6) });
  s.crm_relationships = [{ id: 'RL1', from_contact_id: 'C3', to_contact_id: 'C2', relationship: 'neighbour', reciprocal: null, notes: '', started_on: null, ended_on: null, created_at: ago(9) }];
  s.leads.find(l => l.id === 'L3').told_by_contact_id = 'C2';
  s.property_ties = [{ id: 'TI1', property_id: 'P1', other_id: 'R2', words: 'May sell after them', made_at: ago(3), made_by: H.AGENT, ended_at: null, ended_by: null, created_at: ago(3), updated_at: ago(3) }];
  s.crm_communications = [{ id: 'CM1', channel: 'call', direction: 'out', occurred_at: ago(6), summary: 'Talked the range through', created_at: ago(6) }, { id: 'CM2', channel: 'note', direction: 'internal', occurred_at: ago(5), summary: 'Only a note', created_at: ago(5) }];
  s.crm_communication_links = [{ id: 'CL1', communication_id: 'CM1', contact_id: 'C2', property_id: 'P1', lead_id: 'L10', role: 'about', created_at: ago(6) }, { id: 'CL2', communication_id: 'CM2', contact_id: 'C2', property_id: 'P1', lead_id: null, role: 'about', created_at: ago(5) }];
  return s; };
// the timeline's tests are about Property, which is what Timeline was before 121 put People beside it: they open on it. people: true opens as a new phone does
module.exports = Object.assign({}, H, { seed, line, stp, open: async (b, o) => { const T = await H.open(b, Object.assign({ seed }, o)); if (!o.people) await T.p.evaluate(() => localStorage.setItem('mreLeadsView', '{"rows":"property"}')); return T; } });
