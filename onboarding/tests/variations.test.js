const {chromium}=require('playwright');const fs=require('fs');
const html=fs.readFileSync(require('path').join(__dirname,'..','index.html'),'utf8');
const cat=fs.readFileSync(require('path').join(__dirname,'..','..','catalogue.js'),'utf8');
const mock=fs.readFileSync(require('path').join(__dirname,'mock.js'),'utf8');
(async()=>{
const b=await chromium.launch();const ctx=await b.newContext({viewport:{width:1024,height:900}});
await ctx.route('https://cdn.jsdelivr.net/**',r=>r.fulfill({contentType:'application/javascript',body:mock}));
await ctx.route('https://fonts.googleapis.com/**',r=>r.fulfill({contentType:'text/css',body:''}));
await ctx.route('https://packages.dunnerstunner.co.nz/catalogue.js*',r=>r.fulfill({contentType:'application/javascript',body:cat}));
await ctx.route('https://packages.dunnerstunner.co.nz/onboarding/**',r=>r.fulfill({contentType:'text/html',body:html}));
const p=await ctx.newPage(); const errs=[]; p.on('pageerror',e=>errs.push(e.message)); p.on('console',m=>{if(m.type()==='error')errs.push(m.text())});
const go=async()=>{await p.goto('https://packages.dunnerstunner.co.nz/onboarding/');await p.waitForTimeout(500);};
const draw=async sel=>{const el=await p.$(sel); await el.evaluate(e=>e.scrollIntoView({block:'center'})); const bx=await el.boundingBox(); await p.mouse.move(bx.x+20,bx.y+40); await p.mouse.down(); await p.mouse.move(bx.x+120,bx.y+90,{steps:6}); await p.mouse.move(bx.x+220,bx.y+50,{steps:6}); await p.mouse.up();};
const tick=async sel=>p.$$eval(sel,els=>els.forEach(e=>{e.checked=true;e.dispatchEvent(new Event('change',{bubbles:true}));}));
const out={};
await go(); await p.evaluate(()=>{localStorage.clear();localStorage.setItem('mocksession',JSON.stringify({user:{id:'agent-1',email:'hello@timmcguire.co.nz'}}));
 const db={agreements:[{id:'A1',ref:'MRE-2026-1001',address:'14 Highgate, Maori Hill',status:'countersigned',config:{approach:'invited',flat:'10000',thr:'250000',pct:'3.95',ask:'1150000',appr:'done',mktMode:'build',aml:'Manual',start:'2026-10-20',method:'Price by negotiation'},answers:{pBed:'5'},legal:{choice:'have'},signed_at:'2026-10-20T02:00:00Z',cooling_off_until:'2026-10-21T04:00:00Z',agreement_version:'v3.15-26102026'}],agreement_people:[{id:'P1',agreement_id:'A1',position:1,legal_name:'Jane Smith',pref_name:'Jane',email:'jane@example.com',phone:'021 555 1234',user_id:'v-jane',signed_at:'2026-10-20T02:00:00Z'},{id:'P2',agreement_id:'A1',position:2,legal_name:'Rob Smith',pref_name:'',email:'rob@example.com',phone:'',user_id:'v-rob',signed_at:'2026-10-20T02:05:00Z'}],agreement_events:[],signatures:[],lawyer_links:[],aml_files:[],aml_events:[],email_log:[],cancellation_requests:[]};localStorage.setItem('mockdb',JSON.stringify(db));});
await go(); await p.click('#navDash'); await p.waitForTimeout(500); await p.click('tr[data-ag="A1"]'); await p.waitForTimeout(500); await p.click('[data-agopen="A1"]'); await p.waitForTimeout(400);
await p.click('#newVar'); await p.waitForTimeout(400);
out.h1=await p.textContent('h1');
await tick('[data-vk="reviewUntil"]'); await p.click('[data-vext="90"]'); out.review=await p.inputValue('#vReview');
await tick('[data-vk="commission"]');
{ const sh=async v=>p.click(`label:has(input[name="vAbove"][value="${v}"])`), boxes=()=>p.$$eval('#vFeeBoxes [data-vfee]',L=>L.map(i=>i.dataset.vfee+'='+i.value).join());   // 119: each shape has its own boxes
  await sh('split'); out.kicker=await boxes(); if(out.kicker!=='pct=,thr=,pct2=,min=') errs.push('the kicker\'s boxes: '+out.kicker);
  await p.fill('#vPct','2'); await p.fill('#vThr','600000'); await p.click('#next'); await p.waitForTimeout(200); out.half=await p.textContent('.err'); if(!/the second percentage/.test(out.half)) errs.push('half a kicker goes no further: '+out.half);
  await sh('whole'); if(await boxes()!=='pct=,min=') errs.push('one percentage: '+await boxes()); await sh('pct'); await p.fill('#vFlat','10000'); await p.fill('#vThr','250000'); }
await p.fill('#vPct','3.25');
await tick('[data-vk="marketing"]'); await p.fill('#vMktDesc','Two more weeks of social media advertising'); await p.fill('#vMktAmt','450');
await p.fill('#vReason','More time to reach the right buyer');
await p.screenshot({path:require('path').join(__dirname,'out','v1_edit.png'),fullPage:true});
await p.click('#next'); await p.waitForTimeout(400);
out.issueH1=await p.textContent('h1'); const vwr=async w=>{ if(!await p.$('#varDv .dv-frame [data-dv-page] table')) errs.push(w+': the variation is not in the shared signing viewer'); };   // the signing viewer (Tim, 26 November 2026)
await vwr('Tim signs and issues'); await p.screenshot({path:require('path').join(__dirname,'out','v2_issue.png'),fullPage:true});
await p.click('#next'); await p.waitForTimeout(200); out.noSigErr=await p.textContent('.err');
await draw('#vSigA'); await p.click('#next'); await p.waitForTimeout(500);
out.togetherH1=await p.textContent('h1'); await vwr('signing together');
await p.click('#next'); await p.waitForTimeout(200); out.noTogErr=await p.textContent('.err');
for (const id of ['P1','P2']) { await draw(`[data-vcv="${id}"]`); }
await p.click('#next'); await p.waitForTimeout(200); out.tickErr=await p.textContent('.err');
await tick('[data-vok]'); await p.click('#next'); await p.waitForTimeout(300); out.idErr=await p.textContent('.err');
// 029: each person's photo ID logged by Tim, with his tick
for (const id of ['P1','P2']) { await p.selectOption(`[data-idtype="v${id}"]`,'nz_driver_licence'); await tick(`[data-idok="v${id}"]`); }
await p.click('#next'); await p.waitForTimeout(3200);
await p.screenshot({path:require('path').join(__dirname,'out','v3_detail.png'),fullPage:true});
out.inForce=await p.$eval('[data-var]',e=>e.textContent.replace(/\s+/g,' ').slice(0,300));
out.terms=await p.evaluate(()=>{const h=[...document.querySelectorAll('h3')].find(x=>x.textContent.includes('Terms now in force'));return h?h.parentElement.textContent.replace(/\s+/g,' '):null;});
// second, remote
await p.click('#newVar'); await p.waitForTimeout(400);
await tick('[data-vk="method"]'); await p.selectOption('#vMethod','Auction'); await p.fill('#vMethodDate','Thu 26 Nov 2026, 4pm');
await p.click('#next'); await p.waitForTimeout(400);
await tick('input[name="vMode"][value="remote"]'); await draw('#vSigA'); await p.click('#next'); await p.waitForTimeout(3200);
out.v2=await p.$eval('[data-var]',e=>e.textContent.replace(/\s+/g,' ').slice(0,260));
out.newVarHidden=!(await p.$('#newVar'));
out.inv=await p.evaluate(()=>localStorage.getItem('inv'));
// vendor Jane
await p.setViewportSize({width:390,height:844});
await p.evaluate(()=>localStorage.setItem('mocksession',JSON.stringify({user:{id:'v-jane',email:'jane@example.com'}})));
await go(); await p.waitForTimeout(400);
out.vendorH1=await p.textContent('h1'); await p.screenshot({path:require('path').join(__dirname,'out','v4_vendor.png'),fullPage:true});
out.sideScroll=await p.evaluate(()=>document.documentElement.scrollWidth>window.innerWidth);
await p.click('#next'); await p.waitForTimeout(200); out.vErr=await p.textContent('.err');
await vwr('the vendor\'s phone'); await p.click('#varDvIn'); await p.waitForTimeout(200); if(await p.$eval('#varDv .dv-doc',e=>e.style.zoom)!=='1.25') errs.push('the variation zooms'); await tick('#vOk'); await draw('#vSigV'); await p.click('#next'); await p.waitForTimeout(3200);
out.doneH1=await p.textContent('h1'); out.doneVars=await p.evaluate(()=>[...document.querySelectorAll('.card h3')].filter(h=>h.textContent.startsWith('Variation')).map(h=>h.parentElement.textContent.replace(/\s+/g,' ').slice(0,90)));
await p.screenshot({path:require('path').join(__dirname,'out','v5_done.png'),fullPage:true});
const db=await p.evaluate(()=>JSON.parse(localStorage.getItem('mockdb')));
out.statuses=db.agreement_variations.map(v=>v.number+':'+v.status); out.sigs=db.variation_signatures.length;
out.summary1=db.agreement_variations[0].summary;
out.inv2=await p.evaluate(()=>localStorage.getItem('inv'));
// 029 (Tim, 26 November 2026): in person, the ID check went first, and each signature on Tim's device carries its photo ID type and his tick, never a number
if(!/photo ID you checked/.test(out.idErr||'')) errs.push('in person, the variation asks for the photo ID Tim checked: '+out.idErr);
{ const ip=db.variation_signatures.filter(x=>/In person/.test(String((x.snapshot||{}).signing_method||''))||(x.snapshot||{}).id_check); if(!ip.length||!ip.every(x=>x.snapshot.id_check&&x.snapshot.id_check.type==='nz_driver_licence'&&x.snapshot.id_check.checked===true&&!('number' in x.snapshot.id_check))) errs.push('each in-person variation signature carries Tim\'s ID check'); out.idChecks=ip.length; }
console.log(JSON.stringify(Object.assign(out,{errs}),null,1)); await b.close();})();
