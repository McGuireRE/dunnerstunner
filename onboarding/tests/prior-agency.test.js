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
const tick=async(sel)=>p.$$eval(sel,els=>els.forEach(el=>{el.checked=true;el.dispatchEvent(new Event('change',{bubbles:true}));}));
const go=async()=>{await p.goto('https://packages.dunnerstunner.co.nz/onboarding/');await p.waitForTimeout(500);};
await go(); await p.evaluate(()=>{localStorage.clear();localStorage.setItem('mocksession',JSON.stringify({user:{id:'agent-1',email:'hello@timmcguire.co.nz'}}));}); await go();
await p.click('#navDash'); await p.waitForTimeout(500); await p.click('#newAg'); await p.waitForTimeout(300);
await p.click('#next'); await p.waitForTimeout(200); const e0=await p.textContent('.err');
await p.fill('#tAddr','14 Highgate, Maori Hill, Dunedin'); await p.fill('#t_owners','Margaret Anne Smith, Peter Smith');
await p.fill('#tPeople [data-pk=legal_name]','Margaret Anne Smith'); await p.fill('#tPeople [data-pk=pref_name]','Maggie'); await p.fill('#tPeople [data-pk=email]','maggie@example.com');
await p.click('#tAddP'); await p.fill('#tPeople [data-i="1"] [data-pk=legal_name]','Peter Smith'); await p.fill('#tPeople [data-i="1"] [data-pk=email]','peter@example.com');
await tick('[data-an=titleOk]'); await p.fill('#t_ask','1150000'); await p.fill('#t_pBed','5'); await p.fill('#t_pBath','2');
for(const k of ['work','wt','meth','def']) await tick(`input[name=t_an_${k}][value=no]`); await require('./warm-kit.js').notSure(p);
await p.screenshot({path:require('path').join(__dirname,'out','t1.png'),fullPage:true});
await p.click('#next'); await p.waitForTimeout(400);
const h2=await p.textContent('h1');
await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType','pct'); await p.fill('#t_flat','10000'); await p.fill('#t_thr','250000'); await p.fill('#t_pct','3.5'); await p.waitForTimeout(100); const calc=await p.textContent('#tCalcOut');
await tick('input[name=t_an_prior][value=yes]'); await p.waitForTimeout(100);
await p.click('#next'); await p.waitForTimeout(300); const ePrior=await p.textContent('.err');
await p.fill('#tPrior .pa:nth-child(1) [data-pa=agency]','Smith Realty Ltd'); await p.fill('#tPrior .pa:nth-child(1) [data-pa=agent]','Sam Smith'); await p.fill('#tPrior .pa:nth-child(1) [data-pa=dated]','3 August 2026'); await p.fill('#tPrior .pa:nth-child(1) [data-pa=email]','sam@smithrealty.co.nz');
await p.click('#tAddPA'); await p.fill('#tPrior .pa:nth-child(2) [data-pa=agency]','Harbour Homes'); await p.selectOption('#tPrior .pa:nth-child(2) [data-pa=kind]','General agency');
await p.screenshot({path:require('path').join(__dirname,'out','t2.png'),fullPage:true});
await p.click('#next'); await p.waitForTimeout(400);
const h3=await p.textContent('h1');
// try sign without ticks
const b1=await p.$('[data-signnow]'); 
const cv=await p.$('canvas'); await cv.evaluate(el=>el.scrollIntoView({block:'center'})); await p.waitForTimeout(100); const bb=await cv.boundingBox(); await p.mouse.move(bb.x+20,bb.y+60); await p.mouse.down(); await p.mouse.move(bb.x+200,bb.y+80,{steps:8}); await p.mouse.up();
await b1.click(); await p.waitForTimeout(200); const e3=await p.textContent('.err');
await tick('[data-tmulti=guide]');
await tick('[data-tmulti=acks]');
await tick('input[name=tLegal][value=have]');
await p.screenshot({path:require('path').join(__dirname,'out','t3.png'),fullPage:true});
await b1.click(); await p.waitForTimeout(300); const eNotice=await p.textContent('.err'); const noticeCards=await p.$$eval('.notice h3',e=>e.map(x=>x.textContent));
await tick('[data-tnotice]'); await p.selectOption('[data-idtype]','passport'); await tick('[data-idok]'); await b1.click(); await p.waitForTimeout(3200);
const e4=await p.textContent('.err'); console.log('E4',e4); const after=(await p.textContent('main')).replace(/\s+/g,' ').slice(0,300);
const db1=await p.evaluate(()=>JSON.parse(localStorage.getItem('mockdb')));
const ag=db1.agreements[0];
// send remaining to phones
await p.click('#tSendPhones'); await p.waitForTimeout(3200);
const db2=await p.evaluate(()=>JSON.parse(localStorage.getItem('mockdb')));
const det=(await p.textContent('main')).replace(/\s+/g,' ').slice(0,200);
await p.screenshot({path:require('path').join(__dirname,'out','t4_detail.png'),fullPage:true});
// Peter on his phone
await p.evaluate(()=>localStorage.setItem('mocksession',JSON.stringify({user:{id:'v-peter',email:'peter@example.com'}}))); await go();
// the second owner confirms for themselves on "Before you sign", then signs
for(let i=0;i<4&&!(await p.$('#sig0'));i++){ await p.evaluate(()=>document.querySelectorAll('[data-tickall],[data-multi="guide"],[data-multi="acks"]').forEach(x=>{ if(!x.checked) x.click(); })); await p.click('#next'); await p.waitForTimeout(400); }
const ph1=await p.textContent('h1'); await p.screenshot({path:require('path').join(__dirname,'out','p5_peter.png'),fullPage:true});
const pcv=await p.$('#sig0'); await pcv.evaluate(el=>el.scrollIntoView({block:'center'})); await p.waitForTimeout(100); const pb=await pcv.boundingBox(); await p.mouse.move(pb.x+20,pb.y+60); await p.mouse.down(); await p.mouse.move(pb.x+200,pb.y+80,{steps:8}); await p.mouse.up();
await p.click('#next'); await p.waitForTimeout(300); const pErr=await p.textContent('.err');
await tick('#noticeOk'); await p.click('#next'); await p.waitForTimeout(3200); const pDone=await p.textContent('h1'); const pNotes=await p.evaluate(()=>{const h=[...document.querySelectorAll('h2')].find(x=>x.textContent.includes('previous agency'));return h?h.nextElementSibling.textContent.replace(/\s+/g,' '):null;}); console.log('PNOTES',pNotes);
const db3=await p.evaluate(()=>JSON.parse(localStorage.getItem('mockdb')));
// agent panel
await p.evaluate(()=>localStorage.setItem('mocksession',JSON.stringify({user:{id:'agent-1',email:'hello@timmcguire.co.nz'}}))); await go();
await p.click('#navDash'); await p.waitForTimeout(500); await p.click('tr[data-ag]'); await p.waitForTimeout(500); await p.click('[data-agopen]'); await p.waitForTimeout(500);
await p.screenshot({path:require('path').join(__dirname,'out','p6_panel.png'),fullPage:true});
const panel=await p.$$eval('[data-pan]',e=>e.map(x=>x.querySelector('h3').textContent+' | '+x.querySelector('.status').textContent));
const c1='[data-pan]:nth-of-type(1)';
const cards=await p.$$('[data-pan]');
await (await cards[0].$('[data-nsend]')).click(); await p.waitForTimeout(200); const sErr=await (await cards[0].$('.err')).textContent();
await (await cards[0].$('[data-nrev]')).evaluate(el=>{el.checked=true;}); await (await cards[0].$('[data-nsend]')).click(); await p.waitForTimeout(3200);
const cards2=await p.$$('[data-pan]'); 
await (await cards2[1].$('[data-nmark]')).evaluate(el=>el.click()); await p.waitForTimeout(3200);
const panel2=await p.$$eval('[data-pan]',e=>e.map(x=>x.querySelector('h3').textContent+' | '+x.querySelector('.status').textContent));
const db4=await p.evaluate(()=>JSON.parse(localStorage.getItem('mockdb')));
console.log(JSON.stringify({ePrior,eNotice,noticeCards,pErr,pDone,notices:db3.prior_agency_notices,snapNotices:db3.signatures.map(s=>(s.snapshot.notices||[]).map(n=>n.idx+':'+n.agency)),panel,sErr,panel2,final:db4.prior_agency_notices.map(n=>[n.agency,n.status,n.email,n.sent_method,!!n.reviewed_at]),inv:await p.evaluate(()=>localStorage.getItem('inv'))},null,1));
console.log(JSON.stringify({e0,h2,calc,h3,e3,after,status1:ag.status,signed1:db1.agreement_people.map(x=>[x.legal_name,!!x.signed_at]),legal:ag.legal,status2:db2.agreements[0].status,step:db2.agreements[0].answers._step,interested:db2.agreements[0].answers.interested,det,ph1,errs},null,1));
await b.close();})();
