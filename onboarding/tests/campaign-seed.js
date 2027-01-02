// What the Your campaign tests share: a made-up home with two owners, and a browser that opens the portal and the sellers' own page against the
// mock database. Nothing here is a real person, address or email.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), read = (...p) => fs.readFileSync(path.join(__dirname, ...p), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const AV = '11111111-aaaa-4aaa-8aaa-0000000000d1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000d1', TIM = 'agent-test@example.com', OWNER = 'cm-owner@example.com', CO = 'cm-co@example.com';
const day = n => new Date(Date.now() + n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const SETUP = { v: 1, suburb: 'Cmvale', preparedFor: 'Alex and Sam', note: 'Thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', tabs: { reinz: true }, market: false,
  heard: { lines: [{ text: 'CM more room for the garden', ticked: true }] } };
// SEED({ ask: false }): nothing is asked between the appraisal's pages (128), for a test about something else. SEED({ ask: 'longer' }): the 24 questions from before 139, which every appraisal sent
// before it still asks, as this one's own
function SEED(o) {
  const now = new Date().toISOString(), person = (n, legal, pref, email) => ({ id: '44444444-dddd-4ddd-8ddd-0000000000d' + n, property_id: P1, position: n, legal_name: legal, pref_name: pref, email, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now });
  return { properties: [{ id: P1, address: '8 Campaign Road, Cmvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
    property_people: [person(1, 'Alex Cmowner', 'Alex', OWNER), person(2, 'Sam Cmowner', 'Sam', CO)],
    agreements: [], agreement_people: [], agreement_events: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [], prelistings: [], qa_questions: [], qa_answers: [],
    appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: '8 Campaign Road, Cmvale', prepared_for: 'Alex and Sam', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, asks: o && o.ask === false ? { v: 1, mode: 'none' } : o && o.ask === 'longer' ? require('../src/asks-core.js').clean() : null, kind: 'standard', private_notes: '',
      fields: {}, sections: [] }],
    appraisal_comps: [], appraisal_media: [], storage_objects: {}, site_profile: [{ id: true, name: 'CM Agent', licence: 'CM licence line', phone: '027 000 1111', email: 'cm-agent@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
    suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] };
}
// open() gives { b, errs, expect, mk(width, scheme) -> { ctx, p }, close() }
// open({ old: true }): the database as it was before 128, so a copy sent is sealed at look 19, with the question boxes in its body
async function open(o) {
  const bundle = read('..', 'portal.js'), shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8'), html = read('..', 'index.html'), cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8'), mock = read('mock.js');
  const errs = [], b = await chromium.launch(), expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000); await require('./both-pages.js')(ctx); if (o && o.old) await ctx.addInitScript(() => { try { localStorage.setItem('mockNo128', '1'); } catch (_) {} });
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(OB + '?blank=1', r => r.fulfill({ contentType: 'text/html', body: '<!DOCTYPE html><title>.</title>' }));   // a page with nothing on it, for put()
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message + ' @ ' + String(e.stack || '').split('\n').slice(1, 3).join(' | ')));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept()); return { ctx, p };
  };
  return { b, errs, expect, mk };
}
const wait = (p, ms) => p.waitForTimeout(ms || 500), db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
const edit = (p, code) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, code);
const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.length, email: em } })); }, [seed || null, email, TIM]); };
// the data and who is signed in, from an empty page: an app page still opening could save its old data over the new
const put = async (p, email, d) => { await p.goto(OB + '?blank=1'); await p.evaluate(([s, em, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.length, email: em } })); }, [d, email, TIM]); };
const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
const shot = (p, sel, name) => p.locator(sel).first().screenshot({ path: path.join(__dirname, 'out', 'campaign_' + name + '.png') });
const has = (p, sel) => p.evaluate(s => !!document.querySelector(s), sel), text = (p, sel) => p.evaluate(s => { const e = document.querySelector(s); return e ? e.textContent.replace(/\s+/g, ' ').trim() : ''; }, sel);
// his set-up saved (so the appraisal has its price and sections), then sent to both owners
async function ready(p) { await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(p, 1500); await p.fill('#apsLo0', '520000'); await p.fill('#apsHi0', '560000'); await p.evaluate(() => { const r = document.querySelector('input[name="apsPlan"]'); if (r && !document.querySelector('input[name="apsPlan"]:checked')) r.click(); }); await p.evaluate(() => document.querySelector('#apsSave').click()); await wait(p, 1500); }
async function send(p) { await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500); await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); }); await p.evaluate(() => document.querySelector('#apSendBtn').click()); await wait(p, 2200); }
module.exports = { open, SEED, AV, P1, TIM, OWNER, CO, PB, OB, day, wait, db, edit, signIn, put, side, shot, has, text, ready, send, read };
