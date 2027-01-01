// The journey as a pitch page (Tim, 9 November 2026): a public, shareable page at #journey with a page for each of the nine stops
// at #journey/<slug>. Checks: no sign-in and no private data when signed out; every stop links to its page and every page links on;
// the call to action is on every page; no fees, prices, other agencies or Quiet List wording; no dashes; it fits a phone (390 px)
// in light and dark mode; a signed-in vendor still sees "You are here" and the "Go to this step" guards; the print view works.
const {chromium}=require('playwright');const fs=require('fs'),path=require('path');
const html=fs.readFileSync(path.join(__dirname,'..','index.html'),'utf8');
const cat=fs.readFileSync(path.join(__dirname,'..','..','catalogue.js'),'utf8');
const mock=fs.readFileSync(path.join(__dirname,'mock.js'),'utf8');
const URL='https://packages.dunnerstunner.co.nz/onboarding/';
const W={}; new Function('window',fs.readFileSync(path.join(__dirname,'..','src','strings.js'),'utf8'))(W);
const P=W.JOURNEY_PITCH, SLUGS=P.stops.map(s=>s.slug);
const FACTS=JSON.parse(fs.readFileSync(path.join(__dirname,'files','journey-pitch-facts.json'),'utf8'));
const TITLES=['Thinking of selling','Your updated plan','Meeting Tim','Your agreement','Identity check','Getting ready','On the market','An offer','Sold and settling'];
(async()=>{
const b=await chromium.launch(); const errs=[], fail=[]; const expect=(ok,msg)=>{ if(!ok) fail.push(msg); }; const out={};
const PDF='%PDF-1.4\n% test fixture, not a real guide\n';
const GJ={agency:{file:'rea-agency-agreement-guide-2022-en.pdf',version:'August 2022',title:'Real Estate Authority guide to agency agreements',sha256:'a'.repeat(64),translations:{mi:{file:'rea-agency-agreement-guide-2022-mi.pdf',language:'te reo Māori'},ko:{file:'rea-agency-agreement-guide-2022-ko.pdf',language:'Korean'}}},
  sale_purchase:{file:'rea-sale-purchase-guide-2022-en.pdf',version:'August 2022',title:'Real Estate Authority guide to sale and purchase agreements',sha256:'b'.repeat(64),translations:{mi:{file:'rea-sale-purchase-guide-2022-mi.pdf',language:'te reo Māori'},zh:{file:'rea-sale-purchase-guide-2022-zh.pdf',language:'Simplified Chinese'}}}};
async function setup(o){
  o=o||{};
  const ctx=await b.newContext({viewport:{width:o.w||390,height:844},colorScheme:o.dark?'dark':'light'});
  const reqs=[]; ctx.on('request',r=>reqs.push(r.url()));
  await ctx.route('https://cdn.jsdelivr.net/**',r=>r.fulfill({contentType:'application/javascript',body:mock}));
  await ctx.route('https://fonts.googleapis.com/**',r=>r.fulfill({contentType:'text/css',body:''}));
  await ctx.route('https://packages.dunnerstunner.co.nz/blank.html',r=>r.fulfill({contentType:'text/html',body:'<!doctype html><title>blank</title>'}));
  await ctx.route('https://packages.dunnerstunner.co.nz/catalogue.js*',r=>r.fulfill({contentType:'application/javascript',body:cat}));
  await ctx.route('https://packages.dunnerstunner.co.nz/onboarding/**',r=>r.fulfill({contentType:'text/html',body:html}));
  if(o.guides) await ctx.route('https://packages.dunnerstunner.co.nz/onboarding/assets/guides/**',r=>{ const u=r.request().url(); if(u.endsWith('guides.json')) return r.fulfill({contentType:'application/json',body:JSON.stringify(GJ)}); if(/\.pdf$/.test(u)) return r.fulfill({contentType:'application/pdf',body:PDF}); return r.fulfill({status:404,body:''}); });
  const p=await ctx.newPage(); p.on('pageerror',e=>errs.push(e.message)); p.on('console',m=>{if(m.type()==='error'&&!/Failed to load resource/.test(m.text()))errs.push(m.text())});
  return {ctx,p,reqs};
}
const T0='2026-11-01T00:00:00Z';
const prop=(id,address,stage,extra)=>Object.assign({id,address,title_ref:null,owners_on_title:null,ownership:{},description:{},disclosures:{},stage,stage_at:T0,created_at:T0,updated_at:T0},extra||{});
const pperson=(id,pid,name,email,user)=>({id,property_id:pid,position:1,legal_name:name,pref_name:'',email,phone:'',user_id:user||null,role:'owner',source:'agent',name_from:'agent'});
const ag=(id,pid,status,extra)=>Object.assign({id,ref:'MRE-2026-'+id,address:'x',property_id:pid,status,config:{appr:'done',ask:'875000',flat:'12000',thr:'250000',pct:'2.95',aml:'Manual',approach:'invited'},answers:{_step:7,capacity:'Owners',titleOk:true,gst:'no',pType:'House',work:'no',wt:'no',meth:'no',def:'no',guide:['0','1','2','3','4','5','6','7'],prior:'none'},legal:{choice:'have'},agreement_version:'v3.15-26102026',created_at:T0},extra||{});
const aperson=(id,a,pos,name,email,user,signed,verified)=>({id,agreement_id:a,position:pos,legal_name:name,pref_name:'',email,phone:'',user_id:user,signed_at:signed||null,id_verified_at:verified||null});
const BASE={agreements:[],agreement_people:[],agreement_events:[],signatures:[],lawyer_links:[],aml_files:[],aml_events:[],email_log:[],cancellation_requests:[],prelistings:[],properties:[],property_people:[],property_documents:[]};
// seed from a blank page of the same site, so the app (which saves its own copy of the data as it runs) cannot write the old data back over it
// 075: these homes have no timeline to follow (its read gives nothing), so the marker comes from the property's own stage, as before; with a
// timeline it follows the confirmed stage: timeline-second-pages.test.js
const seed=async(p,db)=>{ await p.goto('https://packages.dunnerstunner.co.nz/blank.html'); await p.evaluate(db=>{localStorage.clear();localStorage.setItem('mockdb',JSON.stringify(db));localStorage.setItem('mockFailRpc','vendor_timeline_read');},Object.assign({},BASE,db)); };
// a fresh load of the page at a hash, optionally signed in; returns the data calls the page made
async function openAt(p,hash,who){
  await p.evaluate(([who])=>{ localStorage.removeItem('callLog'); localStorage.removeItem('mocksession'); if(who) localStorage.setItem('mocksession',JSON.stringify({user:{id:who[0],email:who[1]}})); },[who||null]);
  await p.goto('about:blank'); await p.goto(URL+hash); await p.waitForSelector('#pTitle, .login-card, #main h1',{timeout:8000}).catch(()=>{}); await p.waitForTimeout(500);
}
const calls=p=>p.evaluate(()=>JSON.parse(localStorage.getItem('callLog')||'[]'));
const sideways=p=>p.evaluate(()=>document.documentElement.scrollWidth>window.innerWidth);
const body=p=>p.evaluate(()=>document.querySelector('#main').innerText);
const BAD=/\b(will probably|probably|(?<!most )likely to|expected to|you should expect|within \d+ (days|weeks|months)|in \d+ (days|weeks)|(I|we) guarantee|guaranteed)\b/i;
const OTHERS=/\b(Ray White|Harcourts|Barfoot|Bayleys|Century 21|Mike Pero|Quinovic|LJ Hooker|Sotheby|Professionals Real Estate|Remax|RE\/MAX|Tall Poppy|Lugtons|Trade Me)\b/i;

// ---------- A. strings: one source, in the catalogue, in Tim's voice ----------
{ const all=JSON.stringify(P);
  expect(P.stops.length===9&&new Set(SLUGS).size===9&&SLUGS.every(s=>/^[a-z-]+$/.test(s)),'A: nine stops with their own links');
  expect(P.stops.every(s=>s.faq.length>=4&&s.faq.length<=6),'A: every stop has 4 to 6 questions: '+P.stops.map(s=>s.faq.length));
  expect(P.stops.every(s=>s.lead&&s.short&&s.sum&&s.happens.length&&s.you.length&&s.tim.length&&s.docs.length),'A: every stop has a one-line opening, a summary for each heading, what happens, what you do, what I do and the documents');
  expect(!/[—–]/.test(all),'A: no dashes in the wording');
  expect(!/\$/.test(all)&&!/\d\s?%/.test(all)&&!/\bGST\b/.test(all),'A: no prices, percentages or GST in the wording');
  expect(!OTHERS.test(all),'A: no other agencies named');
  expect(!/quiet list|quiet listing|off-market|off market/i.test(all),'A: no Quiet List or off-market wording');
  expect(!BAD.test(all),'A: no predictions, timeframes or guarantees');
  expect(!/your home\b/i.test(all),'A: "your property", not "your home"');
  expect(!/\b(award|testimonial|days on market|best in)\b/i.test(all),'A: no awards, testimonials or days-on-market claims');
  expect(!/commission/i.test(all),'A: no commission figures or talk of commission');
  const wording=[]; (function w(v,k){ if(k==='slug'||k==='k'||k==='g') return; if(typeof v==='string') wording.push(v); else if(Array.isArray(v)) v.forEach(x=>w(x)); else if(v&&typeof v==='object') Object.keys(v).forEach(x=>w(v[x],x)); })(P);
  const fee=wording.filter(t=>/\bfee\b/i.test(t)); const okFee=t=>/only talk about my fee once you have decided who the best agent is for you|administration fee is set out in your agreement and covers identity checks and onboarding|When do we talk about your fee|A word about my fee|conversation about my fee until you have decided who the best agent is for you|^My fee$|^Fee agreed in writing$|the fee comes last/.test(t);
  expect(fee.length>=4&&fee.every(okFee),'A: every mention of a fee is Tim\'s rule or the administration fee, never a figure: '+fee.filter(t=>!okFee(t)).slice(0,2));
  expect(/agreed with all of the owners, in writing/.test(P.fee)&&/only talk about my fee once you have decided who the best agent is for you/.test(P.fee),'A: the fee wording is exactly Tim\'s rule');
  // the catalogue lists every piece of the wording once, with the checks the strings test makes
  const strs=[]; W.I18N_STRINGS.screens.forEach(([g,l])=>l.forEach(s=>strs.push(s)));
  expect(new Set(strs).size===strs.length,'A: no string is listed twice in the catalogue');
  const grp=W.I18N_STRINGS.screens.find(x=>x[0]==='pitch'); expect(grp&&grp[1].length>200,'A: the journey pages have their own group in the catalogue ('+(grp&&grp[1].length)+')');
  const walk=(v,k,acc)=>{ if(k==='slug'||k==='k'||k==='g') return; if(typeof v==='string') acc.push(v); else if(Array.isArray(v)) v.forEach(x=>walk(x,null,acc)); else if(v&&typeof v==='object') Object.keys(v).forEach(x=>walk(v[x],x,acc)); };
  const mine=[]; walk(P,null,mine); expect(mine.every(s=>strs.includes(s)),'A: every journey page string is in the catalogue: '+mine.filter(s=>!strs.includes(s)).slice(0,2));
  const phs=strs.flatMap(s=>s.match(/\{[^}]*\}/g)||[]); expect(phs.every(x=>/^\{[a-z][a-z0-9]*\}$/.test(x)),'A: placeholders are plain names');
  expect(!strs.some(s=>!s.trim()||s!==s.trim()||/\s{2,}/.test(s)),'A: no blank or padded strings');
  expect(!strs.some(s=>/including his fee/.test(s)),'A: the panel no longer mentions his fee');
  // progressive structure: short points, none longer than about three sentences, one-sentence leads, unique keys, media slots for every point
  const sent=t=>(t.match(/[^.!?]+[.!?]+(\s|$)/g)||[t]).length;
  const longOnes=[]; P.stops.forEach(S=>{ if(sent(S.lead)!==1) longOnes.push(S.slug+' lead'); ['happens','you','tim','docs'].forEach(sec=>S[sec].forEach(pt=>{ if(sent(pt.d)>3) longOnes.push(S.slug+' '+pt.k); if(!pt.t||pt.t.split(' ').length>7) longOnes.push(S.slug+' title '+pt.t); })); S.faq.forEach(f=>{ if(sent(f[1])>3) longOnes.push(S.slug+' faq'); }); });
  expect(!longOnes.length,'A: every lead is one sentence, no point is longer than three sentences, and titles are a few words: '+longOnes.slice(0,3));
  expect(P.stops.every(S=>['happens','you','tim','docs'].every(sec=>new Set(S[sec].map(x=>x.k)).size===S[sec].length)),'A: point keys are unique in each section');
  const M=W.JOURNEY_MEDIA, MH=W.JOURNEY_MEDIA_HINTS;
  expect(P.stops.every(S=>M[S.slug]&&M[S.slug].hero===null&&['happens','you','tim','docs'].every(sec=>S[sec].every(pt=>(sec+'.'+pt.k) in M[S.slug].points&&M[S.slug].points[sec+'.'+pt.k]===null))),'A: the media config has a hero slot and a slot for every point, all empty');
  expect(Object.values(M).every(m=>m.hero===null&&Object.values(m.points).every(v=>v===null)),'A: every media slot is empty (no media has been added)');
  expect(P.stops.every(S=>MH.slots[S.slug]&&['hero','happens','you','tim','docs','faq'].every(k=>MH.slots[S.slug][k]&&MH.slots[S.slug][k].length>15))&&!/[—–]|\$/.test(JSON.stringify(MH)),'A: every slot has a suggestion for what would suit it');
  expect(fs.existsSync(path.join(__dirname,'..','assets','journey','README.md')),'A: the media README is in assets/journey');
  const rd=fs.readFileSync(path.join(__dirname,'..','assets','journey','README.md'),'utf8'); expect(!/[—–]/.test(rd)&&/alt text/i.test(rd)&&/1600/.test(rd)&&/300 ?KB/i.test(rd)&&/rights/i.test(rd)&&/YouTube/.test(rd)&&/Vimeo/.test(rd),'A: the README covers file names, size, alt text, rights and videos, with no dashes');
  out.catalogue={pitch:grp&&grp[1].length,faq:P.stops.map(s=>s.faq.length)};
}

// ---------- B. signed out: public, nothing read, one road with no marker ----------
{ const {ctx,p,reqs}=await setup({guides:true});
  await p.goto(URL); await seed(p,{});
  await openAt(p,'#journey');
  // 038 (Tim, 28 November 2026): every page reads Tim's public profile (his picture and contact, site_profile_public), and nothing else
  let c=(await calls(p)).filter(x=>x!=='rpc:site_profile_public'); out.bCalls=c;
  expect(c.length===0,'B: signed out, the page makes no database, function or sign-in requests beyond Tim\'s public profile: '+JSON.stringify(c));
  expect(!reqs.some(u=>/supabase\.co/.test(u)),'B: no request to the database host: '+reqs.filter(u=>/supabase\.co/.test(u)).slice(0,2));
  expect(await p.textContent('#pTitle')==='Your selling journey','B: the page is Your selling journey');
  expect(await p.title()==='Your selling journey · McGuire Real Estate','B: a proper document title for sharing: '+await p.title());
  expect(!(await p.isVisible('#journeyBtn')),'B: the Journey button is not needed on the journey page');
  const i=await p.evaluate(()=>{ const q=s=>[...document.querySelectorAll('#main '+s)].map(e=>+e.dataset.j); return {plain:q('.jstop.plain'),here:q('.jstop.here'),done:q('.jstop.done'),ticks:document.querySelectorAll('#main .tick-b').length,svgW:Math.round(document.querySelector('#main svg.jmap').getBoundingClientRect().width),read:[...document.querySelectorAll('#main .jcard a.btn')].map(a=>a.getAttribute('href')),links:[...document.querySelectorAll('#main .jstop')].every(e=>e.getAttribute('role')==='link'&&e.getAttribute('tabindex')==='0'&&e.getAttribute('aria-label')),pill:document.querySelectorAll('#main .pill-t').length,h1:document.querySelectorAll('#main h1').length}; });
  expect(i.plain.length===9&&!i.here.length&&!i.done.length&&i.ticks===0&&i.pill===0,'B: signed out is the same map with no marker and no ticks');
  expect(i.read.length===9&&i.read.every((h,k)=>h==='#journey/'+SLUGS[k]),'B: each stop has a Read more link to its own page: '+i.read);
  expect(i.links&&i.h1===1,'B: every stop on the map is a labelled, keyboard reachable link, and there is one heading');
  expect(i.svgW>=330&&i.svgW<=362,'B: the map uses the phone width ('+i.svgW+')');
  expect(!(await sideways(p)),'B: no sideways scroll at 390 px');
  const t=await p.evaluate(()=>document.querySelector('#main').textContent);
  expect(/Book an appraisal with me/.test(t)&&t.includes('027 562 7207')&&t.includes('tim@mcguire.co.nz'),'B: the call to action and Tim\'s contact details are on the page');
  const cta=await p.evaluate(()=>[...document.querySelectorAll('#main .pitch-cta a')].map(a=>a.getAttribute('href')));
  expect(cta.includes('tel:0275627207')&&cta.includes('sms:0275627207')&&cta.includes('mailto:tim@mcguire.co.nz'),'B: call, text and email buttons use the numbers the app already shows: '+cta);
  expect(/only talk about my fee once you have decided who the best agent is for you/.test(t)&&/agreed with all of the owners, in writing/.test(t),'B: the fee rule is stated, with no figure');
  expect(!/[—–]/.test(t)&&!/\$/.test(t)&&!OTHERS.test(t)&&!BAD.test(t),'B: no dashes, prices, other agencies or predictions on screen');
  expect(/Sign in/.test(await p.textContent('[data-psign]')),'B: a quiet way to sign in for sellers already working with Tim');
  expect(!/Queens Drive|Jane|@example/.test(t),'B: nothing personal on the public page');
  // clicking each stop on the map opens its page
  for(let k=1;k<=9;k++){ await openAt(p,'#journey'); await p.click('#main .jstop[data-j="'+k+'"]'); await p.waitForTimeout(250);
    expect(await p.evaluate(()=>location.hash)==='#journey/'+SLUGS[k-1]&&await p.textContent('#pTitle')===TITLES[k-1],'B: stop '+k+' on the map opens its page ('+await p.evaluate(()=>location.hash)+')'); }
  // keyboard: Enter on a stop
  await openAt(p,'#journey'); await p.focus('#main .jstop[data-j="3"]'); await p.keyboard.press('Enter'); await p.waitForTimeout(250);
  expect(await p.evaluate(()=>location.hash)==='#journey/meeting-tim','B: Enter on a stop opens its page');
  // the back button returns to the map, and the title follows
  await p.goBack(); await p.waitForTimeout(300);
  expect(await p.textContent('#pTitle')==='Your selling journey'&&await p.title()==='Your selling journey · McGuire Real Estate','B: the browser Back button returns to the map with its title');
  // an unknown page is the map with a gentle line
  await openAt(p,'#journey/nothing-here'); expect(/not found, so here is the whole road/.test(await body(p))&&await p.textContent('#pTitle')==='Your selling journey','B: an unknown link shows the whole road');
  // signing in is a way out of the page
  await openAt(p,'#journey'); await p.click('[data-psign]'); await p.waitForTimeout(400);
  expect(await p.textContent('main h1')==='Your agency agreement'&&await p.evaluate(()=>location.hash)===''&&await p.title()==='Your agency agreement · McGuire Real Estate'&&await p.isVisible('#journeyBtn'),'B: Sign in leaves the journey page for the sign-in page, and the title and button return');
  // from the sign-in page, the panel's Read more reaches the page
  await p.click('#journeyBtn'); await p.waitForSelector('#journey:not([hidden]) svg.jmap');
  const more=await p.$$eval('#journey .jcard a[data-jmore]',a=>a.map(x=>x.getAttribute('href')));
  expect(more.length===9&&more.every((h,k)=>h==='#journey/'+SLUGS[k]),'B: the panel has Read more on every stop: '+more);
  await p.click('#journey .jcard a[data-jmore="6"]'); await p.waitForTimeout(400);
  expect(await p.evaluate(()=>document.querySelector('#journey').hidden)&&await p.textContent('#pTitle')==='Getting ready'&&await p.evaluate(()=>location.hash)==='#journey/getting-ready','B: Read more closes the panel and opens the stop page');
  c=(await calls(p)).filter(x=>x!=='rpc:site_profile_public'); expect(!c.some(x=>/^(from|rpc|fn):/.test(x)),'B: still no data calls after all that (beyond Tim\'s public profile): '+JSON.stringify(c));
  await ctx.close(); }

// ---------- C. the nine stop pages: complete, linked on, call to action, nothing forbidden, fits a phone in light and dark ----------
for(const dark of [false,true]){
  const {ctx,p}=await setup({guides:true,dark}); await p.goto(URL); await seed(p,{});
  const lab=dark?'dark':'light'; let shot=0;
  for(let k=1;k<=9;k++){
    await openAt(p,'#journey/'+SLUGS[k-1]);
    const d=await p.evaluate(()=>({h1:[...document.querySelectorAll('#main h1')].map(e=>e.textContent),h2:[...document.querySelectorAll('#main .pt-sec > .pt-h .pt-t, #main .p-next h2')].map(e=>e.textContent),qa:document.querySelectorAll('#main .pt-faq').length,open0:document.querySelectorAll('#main .pt-b[aria-expanded="true"]').length,hid0:[...document.querySelectorAll('#main .pt-panel')].every(e=>getComputedStyle(e).visibility==='hidden'),secs:document.querySelectorAll('#main .pt-sec').length,kick:(document.querySelector('.p-kick')||{}).textContent,
      lede:(document.querySelector('.p-open')||{}).textContent||'',links:[...document.querySelectorAll('#main .p-next a, #main .p-crumb a')].map(a=>a.getAttribute('href')+'|'+a.textContent),cta:!!document.querySelector('#main .pitch-cta a[href^="tel:"]'),
      bg:getComputedStyle(document.body).backgroundColor,focus:document.activeElement&&document.activeElement.id,dots:[...document.querySelectorAll('#main .p-dots a')].map(a=>a.getAttribute('href')),cur:(document.querySelector('.p-dots a[aria-current]')||{}).textContent}));
    const Tvis=await body(p);
    const SS=P.stops[k-1], flat=t=>t.replace(/\s+/g,' ').trim();
    expect(d.open0===0&&d.hid0&&d.secs===5,`C${lab}: stop ${k} starts collapsed: ${d.open0} open, five headings`);
    const fv=flat(Tvis); expect(fv.includes(TITLES[k-1])&&fv.includes(flat(SS.lead))&&['happens','you','tim','docs','faq'].every(x=>fv.includes(SS.sum[x]))&&/Book an appraisal with me/.test(fv),`C${lab}: stop ${k} first shows the title, one line, the five summaries and the call to action`);
    expect(![SS.happens[0].d,SS.tim[0].d,SS.faq[0][1]].some(x=>fv.includes(flat(x))),`C${lab}: stop ${k} keeps the detail and the answers folded away`);
    await p.click('[data-ptall]'); await p.waitForTimeout(350);
    const T=await p.evaluate(()=>document.querySelector('#main').innerText);
    expect(d.h1.length===1&&d.h1[0]===TITLES[k-1],`C${lab}: stop ${k} heading ${d.h1}`);
    expect(await p.title()===TITLES[k-1]+' · Your selling journey · McGuire Real Estate',`C${lab}: stop ${k} has its own document title: `+await p.title());
    expect(d.kick==='Stop '+k+' of 9',`C${lab}: stop ${k} says where it sits: ${d.kick}`);
    expect(d.focus==='pTitle',`C${lab}: stop ${k} moves focus to its heading`);
    expect(['What happens at this stop','What you do','What I do for you, and why it matters','Documents and checks','Common questions','What is next'].every(h=>d.h2.includes(h)),`C${lab}: stop ${k} has every section: ${d.h2}`);
    expect(d.qa>=4&&d.qa<=6,`C${lab}: stop ${k} has ${d.qa} questions`);
    expect(d.lede.length>40&&d.lede.length<=200&&(d.lede.match(/[.!?]/g)||[]).length===1,`C${lab}: stop ${k} opens with one warm sentence: ${d.lede.length}`);
    { const old=FACTS[SLUGS[k-1]], nt=flat(T), miss=old.items.flatMap(x=>x.split(/(?<=[.?!])\s+/)).filter(x=>!nt.includes(flat(x))); expect(!miss.length,`C${lab}: stop ${k} still has every fact from before: `+miss.slice(0,2)); }
    expect(d.cta&&/Book an appraisal with me/.test(T)&&T.includes('027 562 7207'),`C${lab}: stop ${k} ends with the call to action`);
    expect(d.links.some(l=>l.startsWith('#journey|')),`C${lab}: stop ${k} links back to the map`);
    if(k<9) expect(d.links.some(l=>l.startsWith('#journey/'+SLUGS[k]+'|Next stop: '+TITLES[k])),`C${lab}: stop ${k} links on to stop ${k+1}: ${d.links}`); else expect(d.links.some(l=>l.startsWith('#journey/'+SLUGS[0]+'|')),`C${lab}: the last stop links back to the first`);
    if(k>1) expect(d.links.some(l=>l.startsWith('#journey/'+SLUGS[k-2]+'|Previous stop')),`C${lab}: stop ${k} links to the one before`);
    expect(d.dots.length===9&&d.cur===String(k),`C${lab}: the nine-stop strip is there and marks stop ${k}`);
    expect(!/[—–]/.test(T),`C${lab}: stop ${k} has no dashes`);
    expect(!/\$/.test(T)&&!/\d\s?%/.test(T),`C${lab}: stop ${k} has no prices or percentages`);
    expect(!OTHERS.test(T)&&!/quiet list|quiet listing|off-market|off market/i.test(T),`C${lab}: stop ${k} names no other agency and says nothing of Quiet Listings`);
    expect(!BAD.test(T),`C${lab}: stop ${k} makes no predictions or guarantees`);
    expect(!/commission/i.test(T)&&!/\bfee\b[^.]*\d/.test(T),`C${lab}: stop ${k} states no commission or fee figure`);
    expect(!/\byour home\b/i.test(T),`C${lab}: stop ${k} says your property`);
    expect(!(await sideways(p)),`C${lab}: stop ${k} has no sideways scroll at 390 px`);
    expect(dark?/^rgb\((2|1)\d?, ?\d+, ?\d+\)$/.test(d.bg)&&parseInt(d.bg.match(/\d+/)[0])<60:parseInt(d.bg.match(/\d+/)[0])>200,`C${lab}: stop ${k} follows ${lab} mode (${d.bg})`);
    const tight=await p.evaluate(()=>[...document.querySelectorAll('#main .card, #main .jcard')].filter(e=>e.scrollWidth>e.clientWidth+1).length); expect(tight===0,`C${lab}: stop ${k}: nothing is wider than its card`);
    if(k===1||k===3||k===4) await p.screenshot({path:path.join(__dirname,'out','pitch_stop'+k+'_'+lab+'_390.png'),fullPage:true});
    // facts: the content has what Tim asked for
    if(k===1) expect(/best price/.test(T)&&/reasons for moving/.test(T)&&/timing/.test(T)&&/defects/.test(T)&&/in person/.test(T)&&/opinion of value/.test(T)&&/reasoning/.test(T)&&/go ahead to a short questionnaire/.test(T),'C: stop 1 covers the visit, the opinion of value, price, reasons, timing and defects, and going on to the questionnaire');
    if(k===1) expect(!/only takes effect/.test(T),'C: the listing-before-appraisal rule is not on stop 1');
    if(k===1) expect(!/two of (the )?three/i.test(T),'C: stop 1 does not state the internal two of three rule');
    if(k===2) expect(/short questionnaire/.test(T)&&/updated plan/.test(T)&&/before any agreement/.test(T)&&/no pressure/.test(T),'C: stop 2 covers the questionnaire, the plan and no pressure');
    if(k===3) expect(/in person or by video/.test(T)&&/talk the plan through/.test(T)&&/only talk about my fee once you have decided who the best agent is for you/.test(T)&&/agreed with all of the owners and confirmed in writing/.test(T)&&/Sometimes people want to get started before my written appraisal arrives/.test(T)&&/only takes effect once you receive it/.test(T)&&/cancel within 2 working days of receiving it, at no cost/.test(T)&&!/By now you have my appraisal/.test(T)&&!/opinion of value/.test(T),'C: stop 3 covers the sit-down, the fee rule and the 2 working days, and the appraisal visit has moved to stop 1');
    if(k===4){ expect(/sole agency agreement/.test(T)&&/legal advice/.test(T)&&/review link to your lawyer/.test(T)&&/cooling-off period applies to residential agency agreements/.test(T)&&/cancellation notice/.test(T)&&/complaints and dispute resolution/i.test(T)&&/List Now/.test(T)&&/up front, in instalments, or have it taken at settlement/.test(T)&&/Any administration fee is set out in your agreement and covers identity checks and onboarding/.test(T)&&/or in person with me/.test(T),'C: stop 4 covers the agreement facts');
      const g=await p.$$eval('#main .p-rea a',a=>a.map(x=>x.href)); expect(g.some(h=>/rea\.govt\.nz.*Agency-agreement-guide/.test(h))&&g.some(h=>/rea\.govt\.nz.*Sale-and-purchase/.test(h)),'C: stop 4 links the REA guides: '+g);
      const tr=await p.$$eval('#main .p-rea [data-rea-lang]',a=>a.map(x=>x.getAttribute('href')));
      expect(tr.some(h=>/rea-agency-agreement-guide-2022-mi\.pdf$/.test(h))&&tr.some(h=>/rea-agency-agreement-guide-2022-ko\.pdf$/.test(h))&&tr.some(h=>/rea-sale-purchase-guide-2022-zh\.pdf$/.test(h)),'C: stop 4 links the REA\'s own translations from guides.json: '+tr);
      expect(/not ours|not mine/.test(T),'C: the translations are said to be the Authority\'s own'); }
    if(k===5) expect(/AML\/CFT/.test(T)&&/in person/.test(T)&&/verification provider/.test(T)&&!/approved provider/.test(T)&&/trust or a company/.test(T)&&/kept securely, as the law requires/.test(T),'C: stop 5 covers the identity check');
    if(k===6) expect(/Vendor Declaration/.test(T)&&/countersign/.test(T)&&/Healthy Homes/.test(T)&&/Before you sell section of your online paperwork/.test(T)&&/LIM report is part of every campaign/.test(T)&&/preparing and presenting/.test(T),'C: stop 6 covers getting ready');
    if(k===7){ expect(/Digital, Premium and Elite/.test(T)&&/build your own/.test(T)&&/trusted suppliers/.test(T)&&/feedback after open homes/.test(T)&&/most likely to love/.test(T),'C: stop 7 covers the marketing');
      const pk=await p.$$eval('#main a',a=>a.map(x=>x.href)); expect(pk.includes('https://packages.dunnerstunner.co.nz/'),'C: stop 7 links to the packages site'); }
    if(k===8) expect(/firm, unconditional deal/.test(T)&&/settlement and possession/.test(T)&&/best price and (the best )?terms/.test(T)&&/guide to sale and purchase agreements/.test(T)&&/lawyers/.test(T),'C: stop 8 covers the offer and the two kinds of timing');
    if(k===9) expect(/unconditional/.test(T)&&/both lawyers/.test(T)&&/settlement and the keys/.test(T),'C: stop 9 covers settling');
  }
  // follow Next from the first stop to the last
  await openAt(p,'#journey/'+SLUGS[0]); const seen=[];
  for(let k=1;k<9;k++){ seen.push(await p.textContent('#pTitle')); await p.click('.p-next a.btn.primary'); await p.waitForTimeout(200); } seen.push(await p.textContent('#pTitle'));
  expect(JSON.stringify(seen)===JSON.stringify(TITLES),`C${lab}: Next stop walks the whole road: ${seen}`);
  // the map from the last page
  await p.click('.p-next a[href="#journey"]'); await p.waitForTimeout(250); expect(await p.textContent('#pTitle')==='Your selling journey',`C${lab}: Back to the map works`);
  // the map page itself, light and dark, with the map contrast
  await openAt(p,'#journey'); expect(!(await sideways(p)),`C${lab}: the map page fits 390 px`);
  const cr=await p.evaluate(()=>{ const lum=([r,g,b])=>{const f=c=>{c/=255;return c<=.03928?c/12.92:Math.pow((c+.055)/1.055,2.4)};return .2126*f(r)+.7152*f(g)+.0722*f(b)}; const rgb=s=>(String(s).match(/[\d.]+/g)||[]).slice(0,3).map(Number); const cr=(a,b)=>{const A=lum(rgb(a))+.05,B=lum(rgb(b))+.05;return Math.max(A,B)/Math.min(A,B)};
    const bg=getComputedStyle(document.body).backgroundColor; const cs=(s,pr,root)=>{const e=(root||document).querySelector(s);return e?getComputedStyle(e)[pr]:null;};
    return [['title on page',cr(cs('.jstop .jt','fill'),bg)],['label text',cr(cs('.p-kick','color'),bg)],['lede',cr(cs('.pitch .lede','color'),bg)],['card text',cr(cs('.jcard p','color'),cs('.jcard','backgroundColor'))],['note text',cr(cs('.pitch-cta p','color'),cs('.pitch-cta','backgroundColor'))],['primary button',cr(cs('.pitch-cta a.btn.primary','color'),cs('.pitch-cta a.btn.primary','backgroundColor'))]].map(([n,v])=>({n,v:Math.round(v*100)/100})); });
  expect(cr.every(x=>x.v>=4.5),`C${lab}: contrast on the journey page: `+JSON.stringify(cr.filter(x=>x.v<4.5)));
  await p.screenshot({path:path.join(__dirname,'out','pitch_map_'+lab+'_390.png'),fullPage:true});
  await ctx.close(); }

// ---------- D. print: a clean leaflet, with Tim's details in plain text ----------
{ const {ctx,p}=await setup({guides:true}); await p.goto(URL); await seed(p,{});
  for(const [hash,name,maxPages] of [['#journey','map',4],['#journey/your-agreement','stop4',8]]){
    await openAt(p,hash); await p.emulateMedia({media:'print'});
    const pr=await p.evaluate(()=>{ const vis=s=>{const e=document.querySelector(s);return !!e&&getComputedStyle(e).display!=='none'&&e.getBoundingClientRect().height>0;}; return {header:vis('header.top'),actions:vis('#actions'),buttons:[...document.querySelectorAll('#main .toolbar, #main .p-top, #main .p-dots, #main .p-crumb')].filter(e=>e.getBoundingClientRect().height>0).length,phead:vis('#main .phead'),h1:vis('#pTitle'),closed:[...document.querySelectorAll('.pt-panel')].filter(e=>!(getComputedStyle(e).visibility==='visible'&&e.getBoundingClientRect().height>0)).length,panels:document.querySelectorAll('.pt-panel').length,text:document.querySelector('#main').innerText,sc:document.documentElement.scrollWidth,iw:window.innerWidth}; });
    expect(!pr.header&&!pr.actions&&pr.buttons===0,'D: '+name+': print hides the app chrome and the buttons');
    expect(pr.panels>=2&&pr.closed===0,'D: '+name+': print opens every section and point ('+pr.closed+' of '+pr.panels+' still closed)');
    expect(pr.phead&&pr.h1,'D: '+name+': print shows the McGuire heading and the page');
    expect(pr.text.includes('027 562 7207')&&pr.text.includes('tim@mcguire.co.nz')&&/Book an appraisal with me/.test(pr.text),'D: '+name+': Tim\'s details and the call to action print as plain text');
    expect(!/Queens Drive|Jane|@example/.test(pr.text),'D: '+name+': nothing personal in print');
    await p.pdf({path:path.join(__dirname,'out','pitch_'+name+'.pdf'),format:'A4',printBackground:true});
    const pdf=fs.readFileSync(path.join(__dirname,'out','pitch_'+name+'.pdf')).toString('latin1'); const pages=(pdf.match(/\/Type\s*\/Page[^s]/g)||[]).length; out['pdf_'+name]=pages;
    expect(pages>=1&&pages<=maxPages,'D: '+name+': prints on a sensible number of A4 pages ('+pages+')');
    await p.emulateMedia({media:'screen'}); }
  await ctx.close(); }

// ---------- E. a signed-in vendor: the same pages with "You are here", reading only what the journey panel reads ----------
const JANE=['v-jane','jane@example.com'];
const world=(stage,o)=>{ o=o||{}; const ver=o.verified?'2026-11-02T00:00:00Z':null, sg=o.signed?'2026-11-02T00:00:00Z':null;
  const w={properties:[prop('PR1','12 Test Street, Dunedin',stage)],property_people:[pperson('PP1','PR1','Jane Smith','jane@example.com','v-jane')],agreements:[ag('A1','PR1',o.ag||'sent')],agreement_people:[aperson('P1','A1',1,'Jane Smith','jane@example.com','v-jane',sg,ver),aperson('P2','A1',2,'Rob Smith','rob@example.com','v-rob',sg,ver)]};
  if(o.step!=null) w.agreements[0].answers._step=o.step; return w; };
{ const {ctx,p}=await setup({guides:true}); await p.goto(URL);
  // what the panel reads (for comparison)
  await seed(p,world('agreement')); await openAt(p,'',JANE); await p.click('#journeyBtn'); await p.waitForSelector('#journey:not([hidden]) svg.jmap'); await p.waitForTimeout(300);
  const panelCalls=await calls(p); const panelFrom=new Set(panelCalls.filter(x=>x.startsWith('from:')));
  await seed(p,world('agreement')); await openAt(p,'#journey',JANE);
  const c=await calls(p); out.eCalls=[...new Set(c)];
  expect(c.filter(x=>x.startsWith('from:')).every(x=>panelFrom.has(x)),'E: the journey page reads only the tables the panel reads: '+[...new Set(c)].filter(x=>x.startsWith('from:')&&!panelFrom.has(x)));
  expect(!c.some(x=>/^fn:/.test(x))&&!c.some(x=>/^from:(aml|agreement_events|email_log|lawyer_links|signatures|property_documents|property_people)/.test(x)&&!panelFrom.has(x)),'E: no functions called and no private records read beyond the panel');
  const i=await p.evaluate(()=>{ const q=s=>[...document.querySelectorAll('#main '+s)].map(e=>+e.dataset.j); return {here:q('.jstop.here'),done:q('.jstop.done'),ahead:q('.jstop.ahead'),pill:(document.querySelector('#main .pill-t')||{}).textContent,addr:(document.querySelector('#main .jaddr')||{}).textContent,aria:document.querySelector('#main .jcard[aria-current="step"]')?document.querySelector('#main .jcard[aria-current="step"] h3').textContent:null}; });
  expect(i.here.length===1&&i.here[0]===4&&JSON.stringify(i.done)==='[1,2,3]'&&i.ahead.length===5,'E: the marker is at stop 4 with 1 to 3 ticked: '+JSON.stringify(i));
  expect(i.pill==='You are here'&&i.aria==='Your agreement','E: it says You are here, and the card is the current step');
  expect(i.addr==='12 Test Street, Dunedin','E: the vendor sees their own address');
  expect(!(await sideways(p)),'E: fits 390 px with the marker');
  expect(!(await p.isVisible('#journeyBtn')),'E: the Journey button is hidden on the journey page itself');
  expect(await p.isVisible('[data-psign]')&&/Go to your page/.test(await p.textContent('[data-psign]')),'E: a way back to their own page');
  // the stop's page says where they are, and offers Go to this step only where there is a page
  await p.click('#main .jcard a[href="#journey/your-agreement"]'); await p.waitForTimeout(300);
  expect(/You are here/.test(await p.textContent('.p-state'))&&await p.isVisible('[data-pgo="4"]')&&/Go to this step/.test(await p.textContent('[data-pgo="4"]')),'E: stop 4 shows You are here and Go to this step');
  await p.goto('about:blank'); await p.goto(URL+'#journey/on-the-market'); await p.waitForTimeout(600);
  expect(!(await p.$('[data-pgo]')),'E: a stop with no page for the vendor (on the market) has no Go to this step');
  await p.goto('about:blank'); await p.goto(URL+'#journey/identity-check'); await p.waitForTimeout(600);
  expect(!(await p.$('[data-pgo]')),'E: the identity stop has no button for someone who has not reached it (the step-skipping guard)');
  await p.goto('about:blank'); await p.goto(URL+'#journey/getting-ready'); await p.waitForTimeout(600);
  expect(!(await p.$('[data-pgo]')),'E: getting ready has no button before signing');
  // Go to this step goes to the real page, and the journey address goes with it
  await p.goto('about:blank'); await p.goto(URL+'#journey/your-agreement'); await p.waitForTimeout(600); await p.click('[data-pgo="4"]'); await p.waitForTimeout(700);
  expect(await p.evaluate(()=>location.hash)===''&&!(await p.$('#pTitle'))&&await p.isVisible('#journeyBtn')&&await p.title()==='Your agency agreement · McGuire Real Estate','E: Go to this step opens the agreement and leaves the journey page: '+await p.textContent('main h1'));
  await p.goto(URL);
  // the guard lets the identity stop through once the vendor has reached it
  await seed(p,world('agreement',{step:8})); await openAt(p,'#journey/identity-check',JANE);
  await p.waitForSelector('[data-pgo="5"]',{timeout:4000}).catch(()=>{}); expect(await p.isVisible('[data-pgo="5"]'),'E: once the vendor has reached the identity step, the button is offered');
  await seed(p,world('signed',{ag:'signed',signed:true,verified:true})); await openAt(p,'#journey/getting-ready',JANE);
  expect(await p.isVisible('[data-pgo="6"]')&&/You are here/.test(await p.textContent('.p-state')),'E: after signing and identity checks, getting ready is the current step and has its button');
  await p.click('[data-pgo="6"]'); await p.waitForTimeout(700); expect(!(await p.$('#pTitle')),'E: and the button opens their paperwork');
  // withdrawn: no marker, whole road
  await seed(p,world('withdrawn',{ag:'sent'})); await openAt(p,'#journey',JANE);
  expect(await p.evaluate(()=>document.querySelectorAll('#main .jstop.plain').length)===9,'E: a withdrawn property shows the whole road with no marker');
  // two properties: choose, then the marker
  const w2=world('agreement'); w2.properties.push(prop('PR2','9 Other Road, Dunedin','plan')); w2.property_people.push(pperson('PP2','PR2','Jane Smith','jane@example.com','v-jane')); w2.prelistings=[{id:'L2',property_id:'PR2',address:'9 Other Road, Dunedin',contact_name:'Jane Smith',contact_email:'jane@example.com',status:'submitted',appraisal:{method:'Auction',price:'',start:'',marketing:'',note:''},answers:{},plan:{pairs:[]},created_at:T0,updated_at:T0,user_id:'v-jane'}];
  await seed(p,w2); await openAt(p,'#journey',JANE);
  expect(await p.isVisible('#pChoose')&&await p.evaluate(()=>document.querySelectorAll('#main .jstop.plain').length)===9,'E: with two properties, the vendor chooses first and no marker is guessed');
  await p.click('[data-ppick="PR2"]'); await p.waitForTimeout(500);
  expect(await p.evaluate(()=>document.querySelectorAll('#main .jstop.here').length)===1&&/9 Other Road/.test(await p.textContent('.jaddr')),'E: after choosing, the marker and address are that property\'s');
  await ctx.close(); }

// ---------- F. the vendor's panel: Read more on every stop, and the old behaviour intact ----------
{ const {ctx,p}=await setup({guides:true}); await p.goto(URL);
  await seed(p,world('agreement')); await openAt(p,'',JANE); await p.click('#journeyBtn'); await p.waitForSelector('#journey:not([hidden]) svg.jmap'); await p.waitForTimeout(300);
  const i=await p.evaluate(()=>({here:[...document.querySelectorAll('#journey .jstop.here')].map(e=>+e.dataset.j),more:[...document.querySelectorAll('#journey a[data-jmore]')].length,go:[...document.querySelectorAll('#journey .jgo')].map(b=>b.dataset.jgo),text:document.querySelector('#journey').innerText}));
  expect(JSON.stringify(i.here)==='[4]'&&i.more===9&&i.go.includes('4'),'F: the panel still shows You are here and its own buttons, and now Read more on all nine: '+JSON.stringify({here:i.here,more:i.more,go:i.go}));
  expect(!/including his fee/.test(i.text),'F: the panel does not mention his fee');
  expect(!(await p.evaluate(()=>document.documentElement.scrollWidth>window.innerWidth||document.querySelector('#journey').scrollWidth>document.querySelector('#journey').clientWidth)),'F: the panel with Read more still fits 390 px');
  // print of the panel hides the new links
  await p.emulateMedia({media:'print'}); expect(await p.evaluate(()=>[...document.querySelectorAll('#journey a[data-jmore]')].every(a=>getComputedStyle(a.closest('.toolbar')).display==='none')),'F: Read more does not print in the panel leaflet'); await p.emulateMedia({media:'screen'});
  // Read more on a stop opens that stop's page with the vendor's marker
  await p.click('#journey a[data-jmore="3"]'); await p.waitForTimeout(600);
  expect(await p.textContent('#pTitle')==='Meeting Tim'&&/Done/.test(await p.textContent('.p-state')),'F: Read more opens the stop page, which knows this vendor has finished stop 3');
  // unsaved typing is protected: a confirm appears and Cancel stays
  await seed(p,{}); await openAt(p,''); await p.fill('#loginEmail','a@b.co'); await p.click('#journeyBtn'); await p.waitForSelector('#journey:not([hidden]) svg.jmap');
  let asked=0; p.once('dialog',d=>{asked++; d.dismiss();}); await p.click('#journey a[data-jmore="2"]'); await p.waitForTimeout(300);
  expect(asked===1&&!(await p.$('#pTitle')),'F: with something typed and unsaved, Read more asks first, and Cancel stays put');
  await ctx.close(); }

// ---------- G. Tim opens the link: the public view, no vendor data ----------
{ const {ctx,p}=await setup({guides:true}); await p.goto(URL);
  await seed(p,world('agreement')); await openAt(p,'#journey',['agent-1','hello@timmcguire.co.nz']);
  const c=await calls(p); expect(!c.some(x=>/^from:/.test(x)),'G: Tim opening the link reads no property data: '+JSON.stringify(c));
  expect(await p.textContent('#pTitle')==='Your selling journey'&&await p.evaluate(()=>document.querySelectorAll('#main .jstop.plain').length)===9,'G: Tim sees the same public map');
  expect(await p.isVisible('#agentNav'),'G: and keeps his own navigation');
  await ctx.close(); }

// ---------- H. no translation files on the server: the page still works ----------
{ const {ctx,p}=await setup({guides:false}); await p.goto(URL); await seed(p,{}); await openAt(p,'#journey/your-agreement');
  expect(await p.$$eval('#main .p-rea a',a=>a.length)===2&&(await p.$$('#main .p-rea [data-rea-lang]')).length===0&&await p.textContent('#pTitle')==='Your agreement','H: with no guides list, the two REA guide links still work and nothing breaks');
  await ctx.close(); }

// ---------- I. the Back button must not throw away typing; the wording fixes ----------
{ const {ctx,p}=await setup({guides:true}); await p.goto(URL);
  const toStop4=async()=>{ await seed(p,world('agreement')); await openAt(p,'#journey',JANE); await p.click('#main .jcard a[href="#journey/your-agreement"]'); await p.waitForTimeout(300); await p.click('[data-pgo="4"]'); await p.waitForTimeout(800); };
  const type=()=>p.evaluate(()=>document.querySelector('#main').dispatchEvent(new Event('input',{bubbles:true})));
  // typed something, Back, say no: stay where they are, the address is restored, and no history is added
  await toStop4(); const len0=await p.evaluate(()=>history.length); await type();
  let asked=0, yes=false; p.on('dialog',d=>{asked++; yes?d.accept():d.dismiss();}); await p.goBack(); await p.waitForTimeout(500);
  expect(asked===1,'I: Back into the journey page with unsaved typing asks first');
  expect(!(await p.$('#pTitle'))&&await p.evaluate(()=>location.hash)===''&&await p.isVisible('#journeyBtn'),'I: saying no keeps the vendor on their page with the address restored: '+await p.evaluate(()=>location.hash));
  expect(await p.evaluate(()=>history.length)<=len0,'I: no history was added by saying no');
  // nothing typed: Back goes straight to the journey page with no question
  await toStop4(); asked=0; await p.goBack(); await p.waitForTimeout(500);
  expect(asked===0&&await p.textContent('#pTitle')==='Your selling journey','I: with nothing typed, Back returns to the journey page without a question');
  // typed something, Back, say yes: the journey page shows
  await toStop4(); await type(); asked=0; yes=true; await p.goBack(); await p.waitForTimeout(600);
  expect(asked===1&&await p.textContent('#pTitle')==='Your selling journey','I: saying yes goes on to the journey page');
  await ctx.close(); }

// ---------- J. progressive disclosure, and room for photos and videos ----------
{ const {ctx,p,reqs}=await setup({guides:true});
  await ctx.route(/https:\/\/(www\.youtube-nocookie\.com|player\.vimeo\.com)\/.*/,r=>r.fulfill({contentType:'text/html',body:'<!doctype html><title>player</title>'}));
  const PNG=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==','base64');
  await ctx.route('https://packages.dunnerstunner.co.nz/onboarding/assets/journey/**',r=>r.fulfill({contentType:'image/png',body:PNG}));
  await p.goto(URL); await seed(p,{});
  const vis=sel=>p.locator(sel).first().isVisible();
  const exp=async sel=>p.getAttribute(sel,'aria-expanded');
  // 1. a section opens and closes, a point inside opens and closes
  await openAt(p,'#journey/meeting-tim');
  const sec1='.pt-sec:nth-of-type(1) > .pt-h > .pt-b';
  expect(await exp('.pt-sec >> nth=0 >> .pt-b >> nth=0')==='false','J: a section starts closed');
  await p.click('.pt-sec >> nth=0 >> .pt-b >> nth=0'); await p.waitForTimeout(350);
  expect(await exp('.pt-sec >> nth=0 >> .pt-b >> nth=0')==='true'&&await vis('.pt-sec >> nth=0 >> .pt-point >> nth=0 >> .pt-b'),'J: tapping a section opens it and shows its points');
  expect(!(await vis('.pt-sec >> nth=0 >> .pt-point >> nth=0 >> .pt-body')),'J: the points inside are still folded');
  await p.click('.pt-sec >> nth=0 >> .pt-point >> nth=0 >> .pt-b'); await p.waitForTimeout(350);
  expect(await vis('.pt-sec >> nth=0 >> .pt-point >> nth=0 >> .pt-body p'),'J: tapping a point opens its detail');
  await p.click('.pt-sec >> nth=0 >> .pt-point >> nth=0 >> .pt-b'); await p.waitForTimeout(350);
  expect(!(await vis('.pt-sec >> nth=0 >> .pt-point >> nth=0 >> .pt-body p')),'J: tapping it again folds it away');
  // closing the section takes an open point out of reach too
  await p.click('.pt-sec >> nth=0 >> .pt-point >> nth=1 >> .pt-b'); await p.waitForTimeout(300); await p.click('.pt-sec >> nth=0 >> .pt-b >> nth=0'); await p.waitForTimeout(350);
  expect(!(await vis('.pt-sec >> nth=0 >> .pt-point >> nth=1 >> .pt-b')),'J: closing a section hides its points, open or not, from sight and the keyboard');
  // 2. Open all and Close all
  expect(/^Open all$/.test(await p.textContent('[data-ptall]')),'J: the page offers Open all');
  await p.click('[data-ptall]'); await p.waitForTimeout(350);
  expect(await p.evaluate(()=>[...document.querySelectorAll('#main .pt-b')].every(b=>b.getAttribute('aria-expanded')==='true'))&&/^Close all$/.test(await p.textContent('[data-ptall]')),'J: Open all opens every section and point, and becomes Close all');
  await p.click('[data-ptall]'); await p.waitForTimeout(350);
  expect(await p.evaluate(()=>[...document.querySelectorAll('#main .pt-b')].every(b=>b.getAttribute('aria-expanded')==='false'))&&/^Open all$/.test(await p.textContent('[data-ptall]')),'J: Close all folds everything away');
  // opening the last one by hand flips the label
  await p.click('[data-ptall]'); await p.waitForTimeout(250); await p.click('.pt-sec >> nth=4 >> .pt-b >> nth=0'); await p.waitForTimeout(250);
  expect(/^Open all$/.test(await p.textContent('[data-ptall]')),'J: the link follows what is open'); await p.click('[data-ptall]'); await p.waitForTimeout(250);
  // 3. the same on the map page
  await openAt(p,'#journey');
  const mp=await p.evaluate(()=>({pts:document.querySelectorAll('#main .pt-b').length,open:document.querySelectorAll('#main .pt-b[aria-expanded="true"]').length,hint:[...document.querySelectorAll('#main .pt-t')].map(e=>e.textContent),lede:document.querySelector('#main .p-open').textContent}));
  expect(mp.pts===2&&mp.open===0&&/A word about my fee/.test(mp.hint)&&mp.lede.length<200,'J: the map page is the map, one line, the call to action and two folded points: '+JSON.stringify(mp));
  expect(!(await vis('#main .pt-point, #main .pt-sec >> nth=1 >> .pt-body p')),'J: the fee note is folded until opened');
  await p.click('.pt-sec >> nth=1 >> .pt-b'); await p.waitForTimeout(350);
  expect(/only talk about my fee once you have decided who the best agent is for you/.test(await p.evaluate(()=>document.querySelector('#main .pt-sec:nth-of-type(2) .pt-body').innerText)),'J: opening the fee note shows Tim\'s fee rule');
  // 4. the keyboard
  await openAt(p,'#journey/your-agreement');
  await p.focus('.pt-sec >> nth=0 >> .pt-b >> nth=0'); await p.keyboard.press('Enter'); await p.waitForTimeout(350);
  expect(await exp('.pt-sec >> nth=0 >> .pt-b >> nth=0')==='true','J: Enter opens a section from the keyboard');
  await p.keyboard.press('Tab'); await p.keyboard.press('Space'); await p.waitForTimeout(350);
  expect(await p.evaluate(()=>document.activeElement.classList.contains('pt-b')&&document.activeElement.closest('.pt-point')!==null&&document.activeElement.getAttribute('aria-expanded')==='true'),'J: Tab moves to the first point and Space opens it');
  await p.keyboard.press('Space'); await p.focus('.pt-sec >> nth=0 >> .pt-b >> nth=0'); await p.keyboard.press('Space'); await p.waitForTimeout(350); await p.focus('.pt-sec >> nth=0 >> .pt-b >> nth=0'); await p.keyboard.press('Tab');
  expect(await p.evaluate(()=>document.activeElement.classList.contains('pt-b')&&document.activeElement.closest('.pt-sec')===document.querySelectorAll('.pt-sec')[1]),'J: with a section closed, Tab skips its folded points');
  const aria=await p.evaluate(()=>[...document.querySelectorAll('#main .pt-b')].every(b=>b.getAttribute('aria-controls')&&document.getElementById(b.getAttribute('aria-controls'))&&b.closest('h2,h3')));
  expect(aria,'J: every button sits in a heading, says what it controls and says whether it is open');
  // 5. reduced motion
  await p.emulateMedia({reducedMotion:'reduce'}); expect(await p.evaluate(()=>parseFloat(getComputedStyle(document.querySelector('.pt-panel')).transitionDuration)===0),'J: with reduced motion the panels do not animate');
  await p.emulateMedia({reducedMotion:'no-preference'}); expect(await p.evaluate(()=>parseFloat(getComputedStyle(document.querySelector('.pt-panel')).transitionDuration)>0&&parseFloat(getComputedStyle(document.querySelector('.pt-panel')).transitionDuration)<=.3),'J: otherwise they open quickly and smoothly');

  // 6. photos and videos: empty slots are invisible, preview shows them
  await openAt(p,'#journey/meeting-tim'); await p.click('[data-ptall]'); await p.waitForTimeout(350);
  expect(await p.evaluate(()=>document.querySelectorAll('#main .p-media, #main .p-slot').length)===0,'J: with no media added, a page has no empty boxes and no gaps');
  await openAt(p,'#journey/meeting-tim?media=preview');
  const nPts=P.stops[2].happens.length+P.stops[2].you.length+P.stops[2].tim.length+P.stops[2].docs.length;
  let pv=await p.evaluate(()=>({slots:document.querySelectorAll('#main .p-slot').length,hero:(document.querySelector('#main h1 ~ .p-slot')||{}).textContent,note:!!document.querySelector('#main .card.note')&&/Preview mode/.test(document.querySelector('#main').textContent),next:document.querySelector('.p-next a.btn.primary').getAttribute('href')}));
  expect(pv.hero&&/^Photo or video here: e\.g\. /.test(pv.hero),'J: preview shows the hero slot as a labelled box with a suggestion: '+pv.hero);
  expect(pv.note&&pv.next==='#journey/an-offer?media=preview'.replace('an-offer','your-agreement'),'J: preview explains itself and carries on to the next page: '+pv.next);
  await p.click('[data-ptall]'); await p.waitForTimeout(350);
  pv=await p.evaluate(()=>({slots:[...document.querySelectorAll('#main .p-slot')].map(e=>e.textContent),printHidden:getComputedStyle(document.querySelector('.p-slot')).display}));
  expect(pv.slots.length===nPts+1&&pv.slots.every(t=>/^Photo or video here: e\.g\. .{15,}/.test(t)),'J: opened in preview, every point has a labelled slot with a suggestion ('+pv.slots.length+' of '+(nPts+1)+')');
  expect(await p.evaluate(()=>[...document.querySelectorAll('#main .pt-point .p-slot')].every(e=>e.closest('.pt-panel')&&e.closest('.pt-body'))),'J: a point\'s slot sits inside the point');
  await p.emulateMedia({media:'print'}); expect(await p.evaluate(()=>[...document.querySelectorAll('#main .p-slot')].every(e=>getComputedStyle(e).display==='none')),'J: preview boxes never print'); await p.emulateMedia({media:'screen'});
  await openAt(p,'#journey?media=preview'); expect(await p.evaluate(()=>document.querySelectorAll('#main .p-slot').length)>=1,'J: the map page has a preview slot too');
  await openAt(p,'#journey/meeting-tim'); expect(await p.evaluate(()=>document.querySelectorAll('#main .p-slot').length)===0,'J: and without the flag nothing shows');

  // 7. a video slot: a still with a play button, and no third-party request until it is tapped
  await openAt(p,'#journey/meeting-tim');
  await p.evaluate(()=>{ const m=window.JOURNEY_MEDIA['meeting-tim']; m.hero={type:'video',src:'https://www.youtube.com/watch?v=dQw4w9WgXcQ',title:'Meet Tim',credit:'Video: Tim McGuire'}; m.points['happens.my-fee']={type:'video',src:'https://vimeo.com/76979871',title:'About fees',credit:''}; });
  reqs.length=0; await p.evaluate(()=>{ location.hash='#journey/identity-check'; }); await p.waitForTimeout(300); await p.evaluate(()=>{ location.hash='#journey/meeting-tim'; }); await p.waitForTimeout(500);
  expect(await p.evaluate(()=>!!document.querySelector('#main h1 ~ .p-video .p-vid .p-play')&&document.querySelector('.p-vid').getAttribute('aria-label')==='Play video: Meet Tim'),'J: a video slot shows a still with a play button and its title');
  expect(!reqs.some(u=>/youtube|vimeo|ytimg/i.test(u)),'J: no request to YouTube or Vimeo before the visitor taps: '+reqs.filter(u=>/youtube|vimeo|ytimg/i.test(u)));
  expect(!(await p.$('#main iframe')),'J: and no player is on the page');
  await p.emulateMedia({media:'print'}); expect(await p.evaluate(()=>!document.querySelector('.p-vid').offsetParent&&/Meet Tim: https:\/\/www\.youtube\.com\/watch\?v=dQw4w9WgXcQ/.test(document.querySelector('#main').innerText)),'J: on paper a video is its title and link, not a player'); await p.emulateMedia({media:'screen'});
  await p.click('.p-vid >> nth=0'); await p.waitForTimeout(500);
  const fr=await p.$eval('#main iframe',f=>({src:f.src,title:f.title,allow:f.getAttribute('allow')}));
  expect(/^https:\/\/www\.youtube-nocookie\.com\/embed\/dQw4w9WgXcQ\?/.test(fr.src)&&/cc_load_policy=1/.test(fr.src)&&fr.title==='Meet Tim','J: tapping play loads the youtube-nocookie player with captions on, titled: '+fr.src);
  expect(reqs.some(u=>/youtube-nocookie\.com\/embed/.test(u))&&!reqs.some(u=>/www\.youtube\.com|ytimg|googlevideo/.test(u)),'J: only after the tap is the privacy player requested');
  await p.click('[data-ptall]'); await p.waitForTimeout(400); reqs.length=0;
  await p.click('.pt-point:has-text("My fee") .p-vid'); await p.waitForTimeout(500);
  expect(reqs.some(u=>/player\.vimeo\.com\/video\/76979871\?dnt=1/.test(u)),'J: a Vimeo video loads with dnt=1 only on tap: '+reqs.filter(u=>/vimeo/.test(u)));
  // a video from anywhere else, or without a title, is refused
  await p.evaluate(()=>{ const m=window.JOURNEY_MEDIA['meeting-tim']; m.hero={type:'video',src:'https://evil.example/watch?v=dQw4w9WgXcQ',title:'Nope'}; m.points['happens.my-fee']={type:'video',src:'https://www.youtube.com/watch?v=dQw4w9WgXcQ',title:''}; });
  await p.evaluate(()=>{ location.hash='#journey/identity-check'; }); await p.waitForTimeout(250); await p.evaluate(()=>{ location.hash='#journey/meeting-tim'; }); await p.waitForTimeout(400);
  expect(await p.evaluate(()=>document.querySelectorAll('#main .p-video, #main .p-vid').length)===0,'J: a video that is not YouTube or Vimeo, or has no title, is not shown');

  // 8. an image slot: lazy, sized, with alt text and a credit; refused without alt text or a credit, or from outside the folder
  const setImg=cfg=>p.evaluate(c=>{ const m=window.JOURNEY_MEDIA['meeting-tim']; m.hero=c; m.points['happens.my-fee']=null; },cfg);
  const showMeeting=async()=>{ await p.evaluate(()=>{ location.hash='#journey/identity-check'; }); await p.waitForTimeout(250); await p.evaluate(()=>{ location.hash='#journey/meeting-tim'; }); await p.waitForTimeout(400); };
  await setImg({type:'image',src:'tim-visit.jpg',alt:'Tim at the front door of a property',credit:'Photo: Tim McGuire'}); await showMeeting();
  const im=await p.evaluate(()=>{ const i=document.querySelector('#main h1 ~ .p-img img'); return i?{src:i.getAttribute('src'),alt:i.alt,lazy:i.loading,w:i.getAttribute('width'),h:i.getAttribute('height'),cap:document.querySelector('.p-img figcaption').textContent}:null; });
  expect(im&&im.src==='assets/journey/tim-visit.jpg'&&im.alt==='Tim at the front door of a property'&&im.lazy==='lazy'&&+im.w>0&&+im.h>0&&im.cap==='Photo: Tim McGuire','J: an image slot shows the picture from assets/journey, lazy, with its size, alt text and credit: '+JSON.stringify(im));
  expect(await p.evaluate(()=>{ const i=document.querySelector('#main .p-img img'); return +i.getAttribute('width')>0&&+i.getAttribute('height')>0&&i.getBoundingClientRect().width<=document.documentElement.clientWidth; }),'J: the image has its width and height set and never grows past the page');
  expect(!(await sideways(p)),'J: a hero photo fits 390 px');
  for(const [why,cfg] of [['no alt text',{type:'image',src:'tim-visit.jpg',credit:'Photo: Tim McGuire'}],['blank alt text',{type:'image',src:'tim-visit.jpg',alt:'   ',credit:'Photo: Tim McGuire'}],['no credit',{type:'image',src:'tim-visit.jpg',alt:'Tim at a door'}],['a file from outside the folder',{type:'image',src:'../secret.jpg',alt:'x',credit:'y'}],['a picture from another site',{type:'image',src:'https://example.com/a.jpg',alt:'x',credit:'y'}]]){
    await setImg(cfg); reqs.length=0; await showMeeting();
    expect(await p.evaluate(()=>document.querySelectorAll('#main .p-img, #main .p-media img').length)===0&&!reqs.some(u=>/secret|example\.com/.test(u)),'J: an image with '+why+' is refused and not requested'); }
  await setImg({type:'image',src:'tim-visit.jpg',alt:'',credit:'Photo: Tim McGuire'}); await p.evaluate(()=>{ location.hash='#journey/meeting-tim?media=preview'; }); await p.waitForTimeout(500);
  expect(/Not shown: this image needs a file from assets\/journey, alt text and a credit/.test(await p.evaluate(()=>document.querySelector('#main h1 ~ .p-slot.bad').textContent)),'J: in preview, a refused image says why');
  // an image inside a point shows only when the point is open
  await p.evaluate(()=>{ const m=window.JOURNEY_MEDIA['meeting-tim']; m.hero=null; m.points['happens.my-fee']={type:'image',src:'fee.png',alt:'A handshake',credit:'Photo: Tim McGuire'}; }); await showMeeting();
  await p.click('.pt-sec >> nth=0 >> .pt-b >> nth=0'); await p.waitForTimeout(300);
  expect(!(await vis('#main .p-img img')),'J: a point\'s photo stays out of sight until that point is open');
  await p.click('.pt-point:has-text("My fee") .pt-b'); await p.waitForTimeout(350); expect(await vis('#main .p-img img'),'J: and shows when it opens');

  // 9. screenshots for Tim: a collapsed page, and the same page in preview with a section and a point open
  await p.evaluate(()=>{ const m=window.JOURNEY_MEDIA['meeting-tim']; m.hero=null; m.points['happens.my-fee']=null; });
  await openAt(p,'#journey/meeting-tim'); await p.addStyleTag({content:'header,.topbar,#hdr{position:static !important}'}); await p.screenshot({path:path.join(__dirname,'out','pitch_collapsed_390.png'),fullPage:true});
  await openAt(p,'#journey/meeting-tim?media=preview'); await p.click('.pt-sec >> nth=0 >> .pt-b >> nth=0'); await p.waitForTimeout(350); await p.click('.pt-sec >> nth=0 >> .pt-point >> nth=0 >> .pt-b'); await p.waitForTimeout(350);
  await p.addStyleTag({content:'header,.topbar,#hdr{position:static !important}'}); await p.evaluate(()=>window.scrollTo(0,0)); await p.screenshot({path:path.join(__dirname,'out','pitch_expanded_preview_390.png'),fullPage:true});
  expect(!(await sideways(p)),'J: the preview page fits 390 px');
  // 10. translation: the browser translates the page text; the protected items keep translate="no"
  await openAt(p,'#journey/meeting-tim'); await p.click('[data-ptall]'); await p.waitForTimeout(400);
  const tr=await p.evaluate(()=>({nt:[...document.querySelectorAll('#main .pitch-cta [translate="no"], #main .pt-body [translate="no"]')].map(e=>e.textContent),lang:document.documentElement.lang}));
  expect(tr.nt.some(t=>/027 562 7207/.test(t))&&tr.nt.some(t=>/tim@mcguire\.co\.nz/.test(t))&&tr.lang==='en','J: the phone number and email stay marked translate="no" and the page is marked English, so browser translation works on the rest: '+JSON.stringify(tr));
  await ctx.close(); }

await b.close();
console.log(JSON.stringify({out,fail,errs:errs.concat(fail.map(x=>'FAILED: '+x))},null,1));
})();
