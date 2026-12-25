(function(){
const DB = JSON.parse(localStorage.getItem('mockdb')||'null') || {agreements:[],agreement_people:[],agreement_events:[],signatures:[],lawyer_links:[],aml_files:[],aml_events:[],email_log:[],cancellation_requests:[]};
window.__mockDB = DB;   // tests reach the mock's own data (as another request would leave it)
const save=()=>{ try{ sharedSync(); }catch(e){ console.warn('sharedSync',e); } try{ leadFileSync(); }catch(e){ console.warn('leadFileSync',e); } try{ reportTrailStop(); }catch(e){ console.warn('reportTrailStop',e); } localStorage.setItem('mockdb',JSON.stringify(DB)); };   // LW0: the shared records follow every write, as the triggers do
const uid=()=>crypto.randomUUID(); const now=()=>new Date().toISOString();
// ── property file emulation (mirrors migrations/001 and 002) ──
const PT=()=>(DB.properties||=[]), PP=()=>(DB.property_people||=[]);
const DESC=['pType','pYear','pBed','pBath','pFloor','pLand','pBuild','pPark','pHeat','pLove','chattels','chatOther'], DISC=['work','workDetail','wt','wtDetail','meth','methDetail','def','defDetail','hazards','hazOther'];
const pick=(j,ks)=>{const o={}; ks.forEach(k=>{ if(j&&k in j) o[k]=j[k]; }); return o;};
function newProp(address){ const p={id:uid(),address:address||'',title_ref:null,owners_on_title:null,ownership:{},description:{},disclosures:{},found:{},provenance:{},stage:'appraisal',stage_at:now(),created_at:now(),updated_at:now()}; PT().push(p); return p; }
const norm=x=>(x||'').toLowerCase().replace(/\s+/g,' ').trim();
const sameName=(a,b)=>{ a=norm(a); b=norm(b); if(!a||!b) return false; if(a===b) return true; const A=a.split(' '), B=b.split(' '); return A.length>1&&B.length>1&&A[0]===B[0]&&A.at(-1)===B.at(-1); };
const nameRank=s=>s==='appraisal'?1:s==='questionnaire'?2:3;
const active=pid=>PP().filter(x=>x.property_id===pid&&(x.role||'owner')!=='former');
function mergePerson(pid,name,pref,email,phone,user,source){ const em=(email||'').trim().toLowerCase(), nm=(name||'').replace(/\s+/g,' ').trim(); if(!nm&&!em) return null;
  let r=active(pid).find(x=>em&&(x.email||'').toLowerCase()===em) || (nm?active(pid).find(x=>(!em||!x.email)&&sameName(x.legal_name,nm)):null);
  if(!r){ r={id:uid(),property_id:pid,position:active(pid).reduce((m,x)=>Math.max(m,x.position),0)+1,legal_name:nm,pref_name:(pref||'').trim(),email:em,phone:(phone||'').trim(),user_id:user||null,source,name_from:source,role:'owner',created_at:now(),updated_at:now()}; PP().push(r); }
  else { if(nm&&(!r.legal_name||nameRank(source)>=nameRank(r.name_from||r.source))){ r.legal_name=nm; r.name_from=source; } if((pref||'').trim()) r.pref_name=pref.trim(); if(em&&!r.email) r.email=em; if((phone||'').trim()) r.phone=phone.trim(); if(user&&!r.user_id) r.user_id=user; if(r.role==='contact'&&source!=='appraisal') r.role='owner'; }
  return r.id; }
const RANK=['appraisal','questionnaire','plan','accepted','agreement','signed','live','under_offer','sold','settled'];
function bump(pid,st){ const p=PT().find(x=>x.id===pid); if(p&&p.stage!=='withdrawn'&&RANK.indexOf(p.stage)<RANK.indexOf(st)){ p.stage=st; p.stage_at=now(); } }
const live=a=>!['ended','cancelled'].includes(a.status);
function syncAgreement(ag,old){ if(!ag.property_id) return; const p=PT().find(x=>x.id===ag.property_id); if(!p) return;
  const others=(DB.agreements||[]).filter(o=>o.property_id===p.id&&o.id!==ag.id&&live(o));
  const changed=!old||old.address!==ag.address||JSON.stringify(old.config)!==JSON.stringify(ag.config)||JSON.stringify(old.answers)!==JSON.stringify(ag.answers);
  if(live(ag)&&changed&&!others.some(o=>(o.created_at||'')>(ag.created_at||''))){ if(ag.address&&!propRemoved(p.id)) p.address=ag.address; /* 058 removed_property_address */ if((ag.config||{}).title) p.title_ref=ag.config.title; if((ag.config||{}).owners) p.owners_on_title=ag.config.owners; Object.assign(p.ownership,pickKeep(p.ownership,pick(ag.answers,['capacity','entity']))); Object.assign(p.description,pickKeep(p.description,pick(ag.answers,DESC))); Object.assign(p.disclosures,pickKeep(p.disclosures,pick(ag.answers,DISC))); }
  if(!live(ag)){ if(old&&live(old)&&!others.length&&!['settled','withdrawn'].includes(p.stage)){ p.stage='withdrawn'; p.stage_at=now(); } }
  else bump(p.id, ['signed','countersigned'].includes(ag.status)?'signed':'agreement'); }
function syncPrelisting(pl,old){ if(!pl.property_id) return; if(old&&old.address!==pl.address&&!(DB.agreements||[]).some(a=>a.property_id===pl.property_id&&live(a))){ const p=PT().find(x=>x.id===pl.property_id); if(p&&!propRemoved(p.id)) p.address=pl.address; } bump(pl.property_id, {appraisal:pl.proceeded_at?'questionnaire':'appraisal',submitted:'questionnaire',plan:'plan',question:'plan',accepted:'accepted'}[pl.status]||'appraisal'); }
function personGone(r){ const ag=(DB.agreements||[]).find(x=>x.id===r.agreement_id); if(!ag||!ag.property_id||!live(ag)) return;
  const onOther=x=>(DB.agreements||[]).some(o=>o.property_id===ag.property_id&&o.id!==ag.id&&live(o)&&DB.agreement_people.some(y=>y.agreement_id===o.id&&((x.email&&(y.email||'').toLowerCase()===x.email)||norm(y.legal_name)===norm(x.legal_name))));
  active(ag.property_id).forEach(x=>{ if(((r.email&&x.email===r.email.toLowerCase())||(!r.email&&norm(x.legal_name)===norm(r.legal_name)))&&!onOther(x)) x.role='former'; }); }
// the guards on signed records (guard_signed_agreement, guard_signed_person)
const noNotes=c=>{ const o=Object.assign({},c||{}); delete o.agent_notes; return JSON.stringify(o); };
// 037 agreements_appr_link (Tim: "Make them one"): config.apprUrl is the one field. A value that looks like our appraisal link
// (appraisal_link_like) must be a sent version's permanent link for the agreement's own property, added only on an unsigned draft;
// anything else typed is left as before (runs before guard_signed_agreement, as the trigger names order them)
const APPR_LINK_RE=/^https:\/\/packages\.dunnerstunner\.co\.nz\/onboarding\/\?appraisal=([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})&v=([1-9][0-9]{0,3})$/;
const apprLinkLike=v=>/dunnerstunner\.co\.nz\/+onboarding/i.test(v)&&/[?&]appraisal=/i.test(v);
function apprLinkGuard(old,nw){ const ov=old?((old.config||{}).apprUrl??null):null, nv=(nw.config||{}).apprUrl??null; if(JSON.stringify(ov)===JSON.stringify(nv)) return;
  if(typeof nv!=='string'||!apprLinkLike(nv)) return;   // free text, as today
  if(old&&(old.status!=='draft'||(nw.status||old.status)!=='draft'||(DB.agreement_people||[]).some(x=>x.agreement_id===old.id&&x.signed_at))) throw new Error('An appraisal link can only be added on a draft agreement that hasn\'t been sent or signed');
  if(!old&&(nw.status||'draft')!=='draft') throw new Error('An appraisal link can only be added on a draft agreement');
  const m=APPR_LINK_RE.exec(nv), pid=nw.property_id||(old&&old.property_id);
  if(!m||!(DB.appraisal_snapshots||[]).some(s=>s.chain_id===m[1]&&s.version===+m[2]&&s.property_id===pid&&!apWithdrawn(s))) throw new Error('That isn\'t the permanent link of an appraisal sent for this property. Use "Use the latest sealed appraisal", or type a different address'); }
function guard(table,r,payload){ if(table==='agreements'&&'config' in payload) apprLinkGuard(r,Object.assign({},r,payload));
  if(table==='agreements'&&(DB.agreement_people||[]).some(x=>x.agreement_id===r.id&&x.signed_at)&&(('address' in payload&&payload.address!==r.address)||('answers' in payload&&JSON.stringify(payload.answers)!==JSON.stringify(r.answers))||('config' in payload&&noNotes(payload.config)!==noNotes(r.config)))) throw new Error('This agreement has been signed, so its terms can no longer be changed');
  if(table==='agreement_people'&&r.signed_at&&['legal_name','email','position'].some(k=>k in payload&&payload[k]!==r[k])) throw new Error('This person has signed, so their name and email can no longer be changed');
  if(table==='property_forms'&&(('status' in payload&&(payload.status==='signed')!==(r.status==='signed'))||['signed_at','countersigned_at','document_id','filing_at'].some(k=>k in payload&&(payload[k]??null)!==(r[k]??null)))) throw new Error('A document is only signed or filed by signing it');
  if(table==='property_forms'&&(DB.form_signatures||[]).some(x=>x.form_id===r.id)){ if(['data','agent_data','kind','form_version','agreement_id','property_id'].some(k=>k in payload&&!same(payload[k],r[k]))) throw new Error('This document has been signed, so it can no longer be changed'); if(r.status==='signed'&&'status' in payload&&payload.status!=='signed') throw new Error('This document has been signed by everyone'); }
  if(['form_signatures','guide_receipts','signatures'].includes(table)) throw new Error('Records in '+table+' cannot be changed or deleted');
  if(table==='properties'&&(('found' in payload&&!same(payload.found,r.found||{}))||('provenance' in payload&&!same(payload.provenance,r.provenance||{})))) throw new Error('Public record values are only saved with Use these'); }
function personSync(ap,old){ const ag=(DB.agreements||[]).find(x=>x.id===ap.agreement_id); if(ag&&ag.property_id&&live(ag)&&old&&old.email&&ap.email&&old.email.toLowerCase()!==ap.email.toLowerCase()&&!active(ag.property_id).some(x=>x.email===ap.email.toLowerCase())) active(ag.property_id).forEach(x=>{ if(x.email===old.email.toLowerCase()) x.email=ap.email.trim().toLowerCase(); }); if(ag&&ag.property_id&&live(ag)) mergePerson(ag.property_id,ap.legal_name,ap.pref_name,ap.email,ap.phone,ap.user_id,'agreement'); }
// backfill on load, like the migration
(DB.agreements||[]).slice().sort((a,b)=>(a.created_at||'')<(b.created_at||'')?-1:1).forEach(ag=>{ if(ag.property_id) return; let p=PT().find(x=>ag.address&&x.address.toLowerCase().trim()===ag.address.toLowerCase().trim()); if(!p) p=newProp(ag.address); ag.property_id=p.id; (DB.agreement_people||[]).filter(x=>x.agreement_id===ag.id).forEach(x=>mergePerson(p.id,x.legal_name,x.pref_name,x.email,x.phone,x.user_id,'agreement')); syncAgreement(ag); if(ag.status==='ended'&&!(DB.agreements||[]).some(o=>o.property_id===p.id&&o.status!=='ended')) p.stage='withdrawn'; });
(DB.prelistings||[]).forEach(pl=>{ if(pl.property_id) return; const ag=(DB.agreements||[]).find(x=>x.id===pl.agreement_id); let p=ag?PT().find(x=>x.id===ag.property_id):PT().find(x=>pl.address&&x.address.toLowerCase().trim()===pl.address.toLowerCase().trim()); if(!p) p=newProp(pl.address); pl.property_id=p.id; mergePerson(p.id,pl.contact_name,'',pl.contact_email,'',pl.user_id,'appraisal'); syncPrelisting(pl); });
// ── LW0, the shared records (mirrors migrations/028): one property profile, one person record, the question bank ──
// The database keeps these in step with triggers; the mock does the same after every write (sharedSync, from save()), recording
// only what changed, so the result is the same as the triggers' (same choice rules: Tim's own entries chosen and ticked, an
// agreement's value chosen only when nothing ticked stands, a record never replacing a person's entry, a cleared value handing over to
// the newest other one). Nobody writes these tables directly; vendors read only their own profile (never Relab) and their own answers.
const PROFILE_KEYS=['rooms_summary','dwellings','living_dining','extra_spaces','ensuites','toilets','garaging','parking_spaces','cladding','roofing','insulation','flooring','glazing','levels','chattels_std','chattels_featured','chattels_removed','outdoor','outlook','pType','pYear','pBed','pBath','pFloor','pLand','pBuild','pPark','pHeat','pLove','chattels','chatOther','title_ref','legal_description','title_type','capital_value','land_value','improvements_value','valuation_ref','rates_council','rates_orc','zone','land_use','owners_relab'];
const PROFILE_LABEL={rooms_summary:'Rooms (your wording)',dwellings:'Dwellings',living_dining:'Living and dining areas',extra_spaces:'Extra spaces',ensuites:'Ensuites',toilets:'Toilets',garaging:'Garaging',parking_spaces:'Parking spaces',cladding:'Cladding',roofing:'Roofing',insulation:'Insulation',flooring:'Flooring',glazing:'Glazing',levels:'Levels',chattels_std:'Standard chattels',chattels_featured:'Featured chattels',chattels_removed:'Chattels to be removed before settlement',outdoor:'Outdoor features',outlook:'Outlook',pType:'Type of property',pYear:'Year built',pBed:'Bedrooms',pBath:'Bathrooms',pFloor:'Floor area (m²)',pLand:'Land area (m²)',pBuild:'Construction',pPark:'Parking',pHeat:'Heating',pLove:'What they love about it',chattels:'Chattels',chatOther:'Other chattels',title_ref:'Title reference',legal_description:'Legal description',title_type:'Title type',capital_value:'Capital value',land_value:'Land value',improvements_value:'Value of improvements',valuation_ref:'Valuation reference',rates_council:'City or district rates',rates_orc:'Regional rates',zone:'District plan zone',land_use:'Land use',owners_relab:'Owners (Relab)'};
const SHARED_TABLES=['first_visits','first_visit_people','property_rooms','tap_list_extras','property_fact_values','property_profile','person_links','crm_contacts','crm_contact_methods','crm_property_links','property_person_roles','qa_answers','qa_questions','profile_keys','shared_record_log'];
const QA_PL={spoke:'other_agents_spoken',spokeFeel:'other_agents_feel',choose:'agent_choice_same_fee',chooseWhy:'agent_choice_why',ideas:'plan_ideas',conf:'plan_confidence',likeMost:'plan_like_most',easyYes:'easy_yes',meet:'meeting_times'};
const FV=()=>(DB.property_fact_values||=[]), PRF=()=>(DB.property_profile||=[]), CT=()=>(DB.crm_contacts||=[]), CM=()=>(DB.crm_contact_methods||=[]), PLK=()=>(DB.person_links||=[]), CPL=()=>(DB.crm_property_links||=[]), QA=()=>(DB.qa_answers||=[]);
const recKind=s=>['council','reinz','relab','title','reader'].includes(s)?'record':'person';
const OFFICIAL_KINDS=['Record of title','Cross lease or unit title document','Survey plan'];
const lwToday=()=>new Date().toLocaleDateString('en-NZ',{day:'numeric',month:'short',year:'numeric',timeZone:'Pacific/Auckland'});
let SEQ=0; const stamp=()=>new Date(Date.now()+(SEQ++)).toISOString();
// After the first review (26 November 2026): 'offer' (a check answer) never replaces a ticked value; the file's values are on the
// profile as Tim's ('Property file'); whatever is chosen is written back to the file (not on the first pass, the backfill); names that
// don't fit are kept apart and flagged; a name holding two people is flagged to be split.
let LW0_BACKFILL=false;   // the first pass: no property file is changed
// an unsigned draft agency agreement follows an official figure and Tim's choice on the profile; never one sent, parked or signed
function profileSyncDraft(pid,key){ if(LW0_BACKFILL||!DESC.includes(key)) return; const c=PRF().find(x=>x.property_id===pid&&x.key===key), f=c&&FV().find(x=>x.id===c.value_id); if(!f||f.value==null) return;
  (DB.agreements||[]).filter(a=>a.property_id===pid&&a.status==='draft'&&!a.signed_at&&!(DB.agreement_people||[]).some(x=>x.agreement_id===a.id&&x.signed_at)).forEach(a=>{ a.answers||={}; if(!sameTxt(a.answers[key],f.value)) a.answers[key]=typeof f.value==='string'||Array.isArray(f.value)?f.value:String(f.value); }); }
const txt=v=>v==null?null:(typeof v==='string'?v:JSON.stringify(v)), sameTxt=(a,b)=>txt(a)===txt(b)||(typeof a!=='object'&&typeof b!=='object'&&String(a)===String(b));
function profileSyncFile(pid,key){ if(LW0_BACKFILL) return; const c=PRF().find(x=>x.property_id===pid&&x.key===key), f=c&&FV().find(x=>x.id===c.value_id); if(!f||f.value==null) return;
  const p=PT().find(x=>x.id===pid); if(!p) return; if(!(DESC.includes(key)||key==='title_ref'||key==='legal_description')) return;
  const cur=DESC.includes(key)?(p.description||{})[key]:key==='title_ref'?p.title_ref:p.legal_description;
  if(cur!=null&&sameTxt(cur,f.value)) return; p.description||={}; profileWriteBack(pid,key,f.value); }
function profileRecord(pid,key,value,source,ref,asOf,sourceName,display,by,choose){
  if(!pid||!key) return null; if(!PROFILE_KEYS.includes(key)&&source!=='council') return null;
  const v=jblank(value)?null:value;
  const last=FV().filter(f=>f.property_id===pid&&f.key===key&&f.source===source).sort((a,b)=>a.recorded_at<b.recorded_at?1:-1)[0];
  let vid;
  if(last&&same(last.value,v)&&(last.display||'')===(display||'')&&(last.source_ref||null)===(ref||null)) vid=last.id;
  else { if(!last&&v==null) return null; const row={id:uid(),property_id:pid,key,value:v,display:display||null,source,source_name:sourceName||null,source_ref:ref||null,as_of:asOf||null,recorded_at:stamp(),recorded_by:by||'agent'}; FV().push(row); vid=row.id; }
  const c=PRF().find(x=>x.property_id===pid&&x.key===key), cv=c?FV().find(f=>f.id===c.value_id):null;
  const setC=(id,by_,tick)=>{ const n={property_id:pid,key,value_id:id,chosen_by:by_,chosen_at:now(),ticked:!!tick,ticked_at:tick?now():null,ticked_by:tick?(by||'agent'):null}; if(c) Object.assign(c,n); else PRF().push(n); };
  // bedrooms are Tim's judgement (27 November 2026): only his own counts are ever chosen; every other sits beside
  if(key==='pBed'&&v!=null&&!(['tim','inspection'].includes(source)||(source==='agreement'&&choose==='agreement'))) choose='never';
  if(v==null){ if(c&&cv&&cv.source===source&&(!c.ticked||choose==='tim')){
      // what the property file still says takes its place (a source going never changes the file), else the newest other value
      const pf=PT().find(x=>x.id===pid)||{}, fv=DESC.includes(key)?(pf.description||{})[key]:key==='title_ref'?pf.title_ref:key==='legal_description'?pf.legal_description:null;
      if(!jblank(fv)&&source!=='tim'){ const fid=profileRecord(pid,key,fv,'tim',null,lwToday(),'Property file',null,by,'never'); setC(fid,'auto',false); return vid; }
      const alt=Object.values(FV().filter(f=>f.property_id===pid&&f.key===key&&f.source!==source&&(key!=='pBed'||['tim','inspection'].includes(f.source))).reduce((m,f)=>{ if(!m[f.source]||m[f.source].recorded_at<f.recorded_at) m[f.source]=f; return m; },{})).filter(f=>f.value!=null).sort((a,b)=>a.recorded_at<b.recorded_at?1:-1)[0];
      if(alt){ setC(alt.id,'auto',false); profileSyncFile(pid,key); } else DB.property_profile=PRF().filter(x=>x!==c); } return vid; }
  if(choose==='never') return vid;
  // the same value as the one chosen, from a draft or the check: the choice stays as it is
  if((choose==='agreement'||choose==='check')&&c&&cv&&sameTxt(cv.value,v)){ profileSyncFile(pid,key); return vid; }
  // Tim's edit to a draft agreement is his choice (Tim, 27 November 2026), except over a fact he cleared, a ticked official figure, or
  // a value he chose on the profile after the agreement had one
  if(choose==='agreement'){ if(c&&cv&&cv.source!==source&&!sameTxt(cv.value,v)&&((cv.source==='tim'&&cv.value==null)||(cv.source==='title'&&c.ticked)||(c.chosen_by==='profile'&&FV().some(a=>a.property_id===pid&&a.key===key&&a.source==='agreement'&&a.recorded_at<c.chosen_at)))){ profileSyncFile(pid,key); return vid; } choose='tim'; }
  if(choose==='beside'){ if(c&&cv&&cv.source!==source&&(c.ticked||cv.source==='tim')&&!sameTxt(cv.value,v)){ profileSyncFile(pid,key); return vid; } choose='tim'; }
  // the disclosures check: Tim's own choice, unless an official figure from the property's documents says something else
  if(choose==='check'){ const off=FV().filter(f=>f.property_id===pid&&f.key===key&&f.source==='title').sort((a,b)=>a.recorded_at<b.recorded_at?1:-1)[0];
    if(off&&off.value!=null&&!sameTxt(off.value,v)&&(!c||c.chosen_by!=='profile')){ if(!c||c.value_id!==off.id) setC(off.id,'auto',true); profileSyncFile(pid,key); profileSyncDraft(pid,key); return vid; } choose='tim'; }
  // an official figure Tim ticked in the import review (record of title, survey plan): wins over a check answer or an informal value,
  // whichever came first; never over a fact he cleared, or a value he chose on the profile once an official figure was there
  if(choose==='official'){ if(c&&cv&&cv.source!==source&&!sameTxt(cv.value,v)&&((cv.source==='tim'&&cv.value==null)||(c.chosen_by==='profile'&&FV().some(t=>t.property_id===pid&&t.key===key&&t.source==='title'&&t.recorded_at<c.chosen_at)))) return vid;
    if(!c||c.value_id!==vid||!c.ticked) setC(vid,'auto',true); profileSyncFile(pid,key); profileSyncDraft(pid,key); return vid; }
  if(choose==='tim'){ setC(vid,'tim',true); profileSyncFile(pid,key); return vid; }
  let move; if(!c) move=true; else if(sameTxt(cv&&cv.value,v)) move=false; else if(c.ticked) move=false; else if(cv&&cv.source===source) move=true; else if(cv&&cv.source==='tim') move=false; else if(recKind(source)==='record'&&recKind(cv&&cv.source)==='person') move=false; else move=true;
  if(move){ setC(vid,'auto',false); profileSyncFile(pid,key); } return vid; }
function profileRead(pid,vendor){
  const ok=f=>!vendor||(f.source!=='relab'&&f.key!=='owners_relab');
  const latest={}; FV().filter(f=>f.property_id===pid&&ok(f)).forEach(f=>{ const k=f.key+'|'+f.source; if(!latest[k]||latest[k].recorded_at<f.recorded_at) latest[k]=f; });
  const L=Object.values(latest), keys=[...new Set(L.map(f=>f.key))];
  return keys.map(k=>{ const c=PRF().find(x=>x.property_id===pid&&x.key===k), cv=c?FV().find(f=>f.id===c.value_id&&ok(f)):null;
    const others=L.filter(f=>f.key===k&&f.value!=null&&(!cv||(f.id!==cv.id&&!sameTxt(f.value,cv.value)))).sort((a,b)=>a.recorded_at<b.recorded_at?1:-1).map(f=>({value_id:f.id,value:f.value,display:f.display,source:f.source,source_name:f.source_name,as_of:f.as_of,recorded_at:f.recorded_at}));
    return {key:k,label:PROFILE_LABEL[k]||k,position:PROFILE_KEYS.includes(k)?PROFILE_KEYS.indexOf(k):500,value_id:cv&&cv.value!=null?cv.id:null,value:cv?cv.value:null,display:cv?cv.display:null,source:cv?cv.source:null,source_name:cv?cv.source_name:null,as_of:cv?cv.as_of:null,recorded_at:cv?cv.recorded_at:null,ticked:!!(c&&c.ticked&&cv&&cv.value!=null),chosen_by:c?c.chosen_by:null,cleared:!!(cv&&cv.value==null),others}; })
    .filter(x=>x.value_id||x.cleared||x.others.length).sort((a,b)=>a.position-b.position||(a.key<b.key?-1:1)); }
function profileWriteBack(pid,key,v){ const p=PT().find(x=>x.id===pid); if(!p) return; if(DESC.includes(key)){ if(v==null) delete p.description[key]; else p.description[key]=(key==='chattels'&&Array.isArray(v))?v:(typeof v==='string'?v:String(v)); } else if(key==='title_ref') p.title_ref=v; else if(key==='legal_description') p.legal_description=v; }
// people: one contact per person (the same email with a name that fits; no email, the same legal name on the property)
const first=s=>norm(s).split(' ')[0];
const joint=s=>/(\s(and|&)\s|&|\+)/i.test(s||'');
const nick=(a,b)=>!!a&&!!b&&(a===b||(Math.min(a.length,b.length)>=3&&(a.startsWith(b)||b.startsWith(a))));
const shortSame=(a,b)=>norm(a).includes(' ')&&norm(b).includes(' ')&&norm(a).replace(/^.* /,'')===norm(b).replace(/^.* /,'')&&nick(first(a),first(b));
function nameFits(c,nm,inf){ const n=norm(nm), one=!n.includes(' '); if(!n) return true; if(joint(nm)||!c||!c.id) return false;
  if(c.legal_name){ if(sameName(c.legal_name,nm)||norm(c.legal_name)===n||shortSame(c.legal_name,nm)) return true; if(!inf) return false; if(norm(c.preferred_name)===n||norm(c.display_name)===n) return true; return one&&nick(n,first(c.legal_name)); }
  if(joint(c.display_name)) return false; let known=false;
  for(const x of [c.display_name,c.preferred_name]){ if(!x||x.includes('@')||!norm(x)) continue; known=true; if(norm(x)===n) return true; if((one||!norm(x).includes(' '))&&nick(first(x),first(nm))) return true; if(shortSame(x,nm)) return true; }
  return !known; }
function personFind(nm,pref,em,pid,inf,src){
  const jt=joint(nm);
  if(em){ const cands=CT().filter(c=>!c.archived_at&&CM().some(m=>m.contact_id===c.id&&m.kind==='email'&&m.value_norm===em)); const fits=jt?[]:cands.filter(c=>nameFits(c,nm,inf));
    if(fits.length===1) return {id:fits[0].id,by:'email'};
    if(fits.length>1){ const best=fits.find(c=>c.legal_name&&nm&&(sameName(c.legal_name,nm)||norm(c.legal_name)===norm(nm))); if(best) return {id:best.id,by:'email'}; const pick=fits.find(c=>c.legal_name)||fits[0]; return {id:pick.id,by:'email',doubt:'The same email belongs to more than one person. Check this is the right one.',dc:(fits.find(c=>c!==pick)||{}).id}; }
    const sur=s=>norm(s).replace(/^.* /,''), likely=cands.slice().sort((a,b)=>((nm.includes(' ')&&sur(b.legal_name)===sur(nm))-(nm.includes(' ')&&sur(a.legal_name)===sur(nm)))||(!!b.legal_name-!!a.legal_name))[0];
    var dbt=cands.length?{doubt:'Same email as another person with a different name, so kept as a separate person. Check whether they are the same.',dc:likely.id}:{}; }
  else if(nm&&pid&&!jt){ const ids=[...new Set(PLK().filter(l=>l.property_id===pid).map(l=>l.contact_id))].filter(id=>{ const c=CT().find(x=>x.id===id); return c&&!c.archived_at&&(norm(c.legal_name)===norm(nm)||(inf&&norm(c.display_name)===norm(nm))); });
    if(ids.length) return {id:ids[0],by:'name',doubt:ids.length>1?'More than one person on this property has this name. Check this is the right one.':null,dc:ids[1]||null};
    const sim=[...new Set(PLK().filter(l=>l.property_id===pid).map(l=>l.contact_id))].map(id=>CT().find(x=>x.id===id)).find(c=>c&&!c.archived_at&&shortSame(c.legal_name||c.display_name,nm));
    if(sim) var dbt={doubt:'A similar name is already on this property, so kept as a separate person. Check whether they are the same.',dc:sim.id}; }
  if(!nm&&!em) return null;
  if(jt) dbt={doubt:'This name looks like more than one person ('+nm.slice(0,80)+'). Split it into one record each.',dc:(dbt||{}).dc||null};
  const c={id:uid(),kind:'person',display_name:(pref||nm||em).slice(0,200),legal_name:inf||jt?null:(nm||null),preferred_name:pref||null,lead_source:src,marketing_consent:'unknown',status:'active',aml_status:'none',created_at:stamp(),updated_at:now()}; CT().push(c);
  return Object.assign({id:c.id,by:'new'},dbt||{}); }
function personLink(src,sid,pid,name,pref,email,phone,inf,role,current,contact){
  if(!sid) return null; const em=(email||'').trim().toLowerCase(), nm=(name||'').replace(/\s+/g,' ').trim(), ph=(phone||'').trim();
  let l=PLK().find(x=>x.source===src&&x.source_id===sid); if(!nm&&!em&&!contact) return l?l.contact_id:null;
  const keep=l&&(l.matched_by==='tim'||(contact&&l.contact_id===contact)||(!contact&&(!em||CM().some(m=>m.contact_id===l.contact_id&&m.kind==='email'&&m.value_norm===em))&&(nameFits(CT().find(c=>c.id===l.contact_id)||{},nm,inf)||(()=>{ const c=CT().find(x=>x.id===l.contact_id); return !!c&&!c.legal_name&&norm(c.display_name)===norm(nm); })())));
  let cid;
  if(keep){ cid=l.contact_id; if(pid) l.property_id=pid; if(role) l.role=role; }
  else { const f=contact?{id:contact,by:'record'}:personFind(nm,pref,em,pid,inf,src); if(!f) return null; cid=f.id; const old=l&&l.contact_id, oldRole=l&&l.role;
    if(!l){ l={id:uid(),source:src,source_id:sid,created_at:now()}; PLK().push(l); }
    Object.assign(l,{contact_id:cid,property_id:pid||l.property_id||null,role:role||null,matched_by:f.by,doubt:f.doubt||null,doubt_contact_id:f.dc||null,updated_at:now()});
    if(old&&old!==cid&&oldRole&&pid) CPL().filter(x=>x.contact_id===old&&x.property_id===pid&&x.role===oldRole&&x.source===src).forEach(x=>{ x.is_current=false; x.ended_on=x.ended_on||now().slice(0,10); }); }
  const addM=(kind,value,vn)=>{ if(!CM().some(m=>m.contact_id===cid&&m.kind===kind&&m.value_norm===vn)) CM().push({id:uid(),contact_id:cid,kind,value,value_norm:vn,is_primary:!CM().some(m=>m.contact_id===cid&&(kind==='email'?m.kind==='email':['mobile','phone'].includes(m.kind))),source:src,created_at:now()}); };
  if(em) addM('email',em,em);
  if(ph){ let vn=ph.replace(/[^0-9+]/g,''); if(vn.startsWith('+64')) vn='0'+vn.slice(3); if(vn) addM(vn.startsWith('02')?'mobile':'phone',ph,vn); }
  const c=CT().find(x=>x.id===cid); if(c){ if(!c.legal_name&&!inf&&nm&&!joint(nm)){ if(c.display_name===em) c.display_name=nm; c.legal_name=nm; } if(!c.preferred_name&&(pref||'').trim()) c.preferred_name=pref.trim(); }
  if(pid&&role){ let x=CPL().find(y=>y.contact_id===cid&&y.property_id===pid&&y.role===role); const cur=current!==false;
    if(!x) CPL().push({id:uid(),contact_id:cid,property_id:pid,role,is_current:cur,started_on:now().slice(0,10),ended_on:cur?null:now().slice(0,10),source:src,created_at:now(),updated_at:now()});
    else { x.is_current=x.source===src?cur:(x.is_current||cur); x.ended_on=x.is_current?null:(x.ended_on||now().slice(0,10)); } }
  return cid; }
function qaPut(key,pid,cid,value,source,ref,byVendor,by){
  const blank=jblank(value)||(typeof value==='string'&&!value.trim()); const i=QA().findIndex(a=>a.question_key===key&&a.source===source&&a.source_ref===ref);
  if(blank){ if(i>=0) QA().splice(i,1); return; }
  if(i>=0){ const a=QA()[i]; if(!same(a.value,value)) a.answered_at=now(); a.value=value; a.property_id=pid||a.property_id; a.contact_id=cid||a.contact_id; a.recorded_by=by; }
  else QA().push({id:uid(),question_key:key,property_id:pid||null,contact_id:cid||null,value,source,source_ref:ref,by_vendor:byVendor,answered_at:now(),recorded_by:by}); }
// the triggers, as one pass over what changed since the last pass
function sharedSync(){
  const seen=(DB._lw0||={});
  const once=(k,sig,fn)=>{ if(seen[k]!==sig){ fn(seen[k]===undefined?null:JSON.parse(seen[k])); seen[k]=sig; } };
  // the first pass is the backfill: each property file's own values first, as Tim's; no file is changed
  LW0_BACKFILL=!seen._done;
  if(LW0_BACKFILL) PT().forEach(p=>{ Object.entries(p.description||{}).forEach(([k,v])=>{ if(DESC.includes(k)&&!jblank(v)) profileRecord(p.id,k,v,'tim',null,lwToday(),'Property file',null,'backfill','auto'); });
    if((p.title_ref||'').trim()) profileRecord(p.id,'title_ref',p.title_ref,'tim',null,lwToday(),'Property file',null,'backfill','auto'); });
  (DB.agreement_people||[]).forEach(ap=>{ const ag=(DB.agreements||[]).find(x=>x.id===ap.agreement_id)||{}; const sig=JSON.stringify([ap.legal_name,ap.pref_name,ap.email,ap.phone,ag.property_id]);
    once('ap:'+ap.id,sig,()=>{ const cap=(ag.answers||{}).capacity; const cid=personLink('agreement_people',ap.id,ag.property_id,ap.legal_name,ap.pref_name,ap.email,ap.phone,false,!cap||cap==='Owners'?null:cap==='Trustee'?'trustee':'vendor',!['ended','cancelled'].includes(ag.status)); if(!ap.signed_at&&cid) ap.contact_id=cid; }); });
  PP().forEach(x=>once('pp:'+x.id,JSON.stringify([x.legal_name,x.pref_name,x.email,x.phone,x.role,x.name_from]),()=>{ const cid=personLink('property_people',x.id,x.property_id,x.legal_name,x.pref_name,x.email,x.phone,(x.name_from??x.source??'')==='appraisal',x.role==='contact'?'contact':'owner',x.role!=='former'); if(cid) x.contact_id=cid; }));
  (DB.prelistings||[]).forEach(pl=>{ once('pl:'+pl.id,JSON.stringify([pl.contact_name,pl.contact_email,pl.property_id,pl.status]),()=>personLink('prelisting',pl.id,pl.property_id,pl.contact_name,null,pl.contact_email,null,true,null,pl.status!=='closed'));
    const cid=(PLK().find(l=>l.source==='prelisting'&&l.source_id===pl.id)||{}).contact_id||null;
    Object.entries(QA_PL).forEach(([k,q])=>once('plq:'+pl.id+':'+k,JSON.stringify([(pl.answers||{})[k]??null,pl.property_id]),()=>qaPut(q,pl.property_id,cid,(pl.answers||{})[k],'questionnaire',pl.id,true,pl.contact_email))); });
  PT().forEach(p=>Object.keys(Object.assign({},p.found||{},JSON.parse(seen['found:'+p.id]||'{}'))).forEach(k=>{ const v=(p.found||{})[k]; once('found:'+p.id+':'+k,JSON.stringify(v??null),()=>{
    const f=v||{}; const pk=['title_ref','legal_description'].concat(DESC).includes(f.field)?f.field:k; const ch=!v?'tim':(f.field&&!f.written?'never':LW0_BACKFILL?'beside':'tim');
    profileRecord(p.id,(v?pk:(JSON.parse(seen['foundkey:'+p.id+':'+k]||'null')||k)),v?f.value:null,'council',null,f.as_of_label||f.as_of||(f.fetched_at||'').slice(0,10),f.source_name,f.display,'agent',ch);
    if(v) seen['foundkey:'+p.id+':'+k]=JSON.stringify(pk); }); }));
  PT().forEach(p=>{ seen['found:'+p.id]=JSON.stringify(Object.fromEntries(Object.keys(Object.assign({},JSON.parse(seen['found:'+p.id]||'{}'),p.found||{})).map(k=>[k,1]))); });
  (DB.agreements||[]).forEach(ag=>{ if(!ag.property_id||['ended','cancelled'].includes(ag.status)) return; DESC.forEach(k=>once('aga:'+ag.id+':'+k,JSON.stringify([(ag.answers||{})[k]??null,ag.property_id]),prev=>{ const v=(ag.answers||{})[k]; if(jblank(v)&&(!prev||jblank(prev[0]))) return; profileRecord(ag.property_id,k,v,'agreement',ag.id,lwToday(),'Agency agreement '+(ag.ref||''),null,'agent',LW0_BACKFILL||ag.status!=='draft'?'auto':'agreement'); })); });
  (DB.agreements||[]).forEach(ag=>{ if(!ag.property_id||ag.status!=='draft') return; once('agch:'+ag.id,JSON.stringify((ag.answers||{}).chattels??null),prev=>{ if(prev!==null&&window.FVC) fvChattelsFromAgreement(ag); }); });
  (DB.property_inspections||[]).forEach(i=>DESC.forEach(k=>once('insp:'+i.id+':'+k,JSON.stringify((i.facts||{})[k]??null),prev=>{ const v=(i.facts||{})[k]; if(jblank(v)&&prev===null) return; profileRecord(i.property_id,k,v,'inspection',i.id,lwToday(),'Inspect a property',null,i.created_by,(i.conflicts||{})[k]?'never':LW0_BACKFILL?'beside':'check'); })));
  // official figures from a record of title or survey plan among the property's documents (read_result.fields from the reader)
  (DB.property_documents||[]).forEach(dc=>{ const on=!dc.archived_at&&OFFICIAL_KINDS.includes(dc.kind); const fields=on&&dc.read_result&&Array.isArray(dc.read_result.fields)?dc.read_result.fields:[];
    once('doc:'+dc.id,JSON.stringify([on,fields]),prev=>{
      const keyOf=x=>x.key==='pLand'?'pLand':x.key==='title'?'title_ref':null, ok=x=>keyOf(x)&&/(title|survey|plan|cross lease|unit title|\bct\b|\bdp\b)/i.test(x.source||'');
      const srcOf=x=>x.ticked===true?'title':'reader';
      if(!on){ if(prev&&prev[0]) (prev[1]||[]).filter(ok).forEach(x=>{ if(FV().some(f=>f.property_id===dc.property_id&&f.key===keyOf(x)&&f.source===srcOf(x)&&f.source_ref===dc.id)) profileRecord(dc.property_id,keyOf(x),null,srcOf(x),dc.id,null,dc.kind,null,'agent','auto'); }); return; }
      fields.filter(ok).forEach(x=>{ const k=keyOf(x), tk=x.ticked===true, raw=tk&&x.used!=null?x.used:x.value;
        const v=!tk?String(x.value).trim():k==='pLand'?(String(raw).match(/[0-9]+(\.[0-9]+)?/)||[String(raw)])[0]:String(raw).trim();
        profileRecord(dc.property_id,k,v,srcOf(x),dc.id,lwToday(),tk?dc.kind+(x.source?' ('+x.source+')':''):'From the '+String(dc.kind).toLowerCase()+', not checked',null,'agent',!tk||LW0_BACKFILL?'never':'official'); }); }); });
  seen._done=1; LW0_BACKFILL=false;
}
// ── LW1, the first visit (mirrors migrations/031_first_visit.sql) ──
// first_visits, first_visit_people, property_rooms and tap_list_extras: Tim reads them; nobody writes them directly (they are in
// SHARED_TABLES above); vendors read none. The functions: who's here through mergePerson (the informal 'appraisal' source) and LW0's
// person links; answers to the question bank (source 'first_visit', Tim's notes, never the vendor's words); rooms, with the bedroom
// count and the room wording from Tim's calls only; tap-list facts as Tim's own entries ("First visit", the check's rule). With no
// signal (mockOffline, or the browser offline) every call fails as it would.
const FVQ=['goals','timing','timing_when','reason_selling','motivation','price_thoughts','appraised_before','plans_after','also_buying','best_of_home','best_of_area','other_agents_spoken','other_agents_feel','preferred_agent','agent_choice_same_fee','agent_choice_why','plan_ideas','plan_confidence','plan_like_most','easy_yes','meeting_times','privacy','own_words','tim_price_fit','tim_motivation_fit','tim_time_fit','tim_notes',
  'why_talk','client_heart','story_bought','story_surprised','story_setting','story_layout','story_location','story_use','ib_stage','ib_pets','ib_hobbies','ib_children','ib_mobility','ib_vehicles','ib_leanings','ib_situation','ideal_for','wd_in_mind'];
const FV_FACTS=['pType','title_type','dwellings','living_dining','pBath','ensuites','toilets','garaging','parking_spaces','cladding','roofing','insulation','flooring','glazing','levels','extra_spaces','chattels_std','chattels_featured','chattels_removed','outdoor','outlook'];
const FVT=()=>(DB.first_visits||=[]), FVP=()=>(DB.first_visit_people||=[]), PRM=()=>(DB.property_rooms||=[]), TLE=()=>(DB.tap_list_extras||=[]);
const ROOM_CLASS=['bedroom','study','office','living','studio','sleepout','flexible'];
// the visit's own entry: only when it says something new; once something else was chosen after the visit first noted the fact, beside it
function fvRecord(pid,key,val,vid,name,by){ const mine=FV().filter(f=>f.property_id===pid&&f.key===key&&f.source==='tim'&&f.source_ref===vid).sort((a,b)=>a.recorded_at<b.recorded_at?-1:1), last=mine[mine.length-1];
  if(last&&sameTxt(last.value,val)) return last.id; const c=PRF().find(x=>x.property_id===pid&&x.key===key), cv=c&&FV().find(f=>f.id===c.value_id);
  const later=mine.length&&c&&!(cv&&cv.source==='tim'&&cv.source_ref===vid)&&c.chosen_at>mine[0].recorded_at;
  return profileRecord(pid,key,val,'tim',vid,lwToday(),name,null,by,later?'never':'check'); }
function fvClear(pid,key,vid,name,by){ const c=PRF().find(x=>x.property_id===pid&&x.key===key), cv=c&&FV().find(f=>f.id===c.value_id);
  if(!cv||cv.source!=='tim'||cv.source_ref!==vid||cv.value==null) return false; profileWriteBack(pid,key,null);
  const row={id:uid(),property_id:pid,key,value:null,source:'tim',source_name:name,source_ref:vid,as_of:lwToday(),recorded_at:stamp(),recorded_by:by}; FV().push(row); Object.assign(c,{value_id:row.id,chosen_by:'profile',chosen_at:stamp(),ticked:false,ticked_at:null,ticked_by:null});
  if(DESC.includes(key)) (DB.agreements||[]).filter(a=>a.property_id===pid&&a.status==='draft'&&!a.signed_at&&same((a.answers||{})[key],cv.value)).forEach(a=>{ delete a.answers[key]; }); return true; }
function fvRoomsProfile(pid,vid,by){ const L=PRM().filter(r=>r.property_id===pid&&!r.archived_at), nb=L.filter(r=>r.tim_class==='bedroom').length;
  if(nb===0&&(L.some(r=>r.base==='bedroom'&&!r.tim_class)||!L.some(r=>r.base==='bedroom'||r.tim_class))){ fvClear(pid,'pBed',vid,'First visit: your call on each room',by); fvClear(pid,'rooms_summary',vid,'First visit: your call on each room',by); fvRoomCounts(pid,vid,by); return; }
  const ONE={study:'study',office:'office',studio:'studio',sleepout:'sleepout',flexible:'flexible room'}, MANY={study:'studies',office:'offices',studio:'studios',sleepout:'sleepouts',flexible:'flexible rooms'};
  const g={}; L.slice().sort((a,b)=>(a.position||0)-(b.position||0)).forEach(r=>{ if(ONE[r.tim_class]) g[r.tim_class]=(g[r.tim_class]||0)+1; });
  const parts=Object.keys(g).map(c=>g[c]>1?g[c]+' '+MANY[c]:ONE[c]), extra=!parts.length?'':parts.length===1?parts[0]:parts.slice(0,-1).join(', ')+' and '+parts[parts.length-1];
  fvRecord(pid,'pBed',String(nb),vid,'First visit: your call on each room',by);
  fvRecord(pid,'rooms_summary',nb+' bedroom'+(nb===1?'':'s')+(extra?' plus '+extra:''),vid,'First visit: your call on each room',by);
  fvRoomCounts(pid,vid,by); }
// 057 Facts flow: the counts and extra spaces from the rooms, and the older boxes from the taps. His own count ("First visit") holds until
// he clears it; what he typed on the file, his draft agreement or his check answer stays, the worked-out value beside it.
const FV_COUNTS={pBath:['bathroom'],ensuites:['ensuite'],toilets:['toilet'],living_dining:['living','dining','family_room','lounge','open_plan']};
const FV_EXTRAS={flat:'Flat',conservatory:'Conservatory or sunroom',guest_house:'Guest house',study:'Study',gym:'Gym',workshop:'Workshop',rumpus:'Rumpus',sleepout:'Sleepout',sauna:'Sauna',cinema:'Cinema',games_room:'Games room',studio:'Studio',storage:'Storage',attic:'Attic',office:'Office',library:'Library',media_room:'Media room',basement:'Basement',cellar:'Cellar',wine_cellar:'Wine cellar'};
const FV_DERIVED=['pBath','ensuites','toilets','living_dining','garaging','extra_spaces'];
const FV_SORT_CALL={bedroom:'bedroom',living:'living',open_plan:'living',family_room:'living',lounge:'living',study:'study',office:'office',studio:'studio',sleepout:'sleepout'};
function fvDerive(pid,key,val,vid,name,by,hand){ const mine=FV().filter(f=>f.property_id===pid&&f.key===key&&f.source==='tim'&&f.source_ref===vid).sort((a,b)=>a.recorded_at<b.recorded_at?-1:1), last=mine[mine.length-1];
  if(hand&&((FVT().find(x=>x.id===vid)||{}).own_counts||[]).includes(key)) return;
  if(hand&&last&&last.source_name==='First visit'&&last.value!=null) return;
  const c=PRF().find(x=>x.property_id===pid&&x.key===key), cv=c&&FV().find(f=>f.id===c.value_id), free=!cv||(cv.source==='tim'&&cv.source_ref===vid)||!['tim','agreement','inspection'].includes(cv.source);
  if(val==null||(Array.isArray(val)&&!val.length)){ if(free) fvClear(pid,key,vid,name,by); return; }
  if(free) fvRecord(pid,key,val,vid,name,by); else if(!last||!sameTxt(last.value,val)) profileRecord(pid,key,val,'tim',vid,lwToday(),name,null,by,'never'); }
function fvRoomCounts(pid,vid,by){ const L=PRM().filter(r=>r.property_id===pid&&!r.archived_at).sort((a,b)=>(a.position||0)-(b.position||0)), nm='First visit: from your rooms';
  const keeps=r=>!r.tim_class||r.tim_class==='flexible'||r.tim_class===FV_SORT_CALL[r.base];
  Object.keys(FV_COUNTS).forEach(k=>{ const n=L.filter(r=>(FV_COUNTS[k].includes(r.base)&&keeps(r))||(k==='living_dining'&&r.tim_class==='living')).length; fvDerive(pid,k,n>0?String(n):null,vid,nm,by,true); });
  const cars=L.filter(r=>r.base==='garage'&&+r.cars>0).reduce((s,r)=>s+ +r.cars,0); fvDerive(pid,'garaging',cars>0?String(cars):null,vid,nm,by,true);
  const ex=[]; L.forEach(r=>{ const t=FV_EXTRAS[r.base]; if(t&&keeps(r)&&!ex.includes(t)) ex.push(t); }); fvDerive(pid,'extra_spaces',ex.length?ex:null,vid,nm,by,true);
  fvCompose(pid,vid,by); }
function fvCompose(pid,vid,by){ const ch=k=>{ const c=PRF().find(x=>x.property_id===pid&&x.key===k), f=c&&FV().find(y=>y.id===c.value_id); return f?f.value:null; };
  const list=k=>{ const v=ch(k); return Array.isArray(v)?v.map(x=>String(x).toLowerCase()):[]; }, num=k=>{ const v=ch(k); return /^\d{1,3}$/.test(String(v==null?'':v))?+v:null; };
  const and=a=>!a.length?null:a.length===1?a[0]:a.slice(0,-1).join(', ')+' and '+a[a.length-1], cap=s=>s?s[0].toUpperCase()+s.slice(1):null, nm='First visit: from your taps';
  const cl=list('cladding'), rf=list('roofing'); fvDerive(pid,'pBuild',cap([and(cl),rf.length?and(rf)+' roof':null].filter(Boolean).join('; ')),vid,nm,by,false);
  const g=num('garaging'), ps=num('parking_spaces'); fvDerive(pid,'pPark',cap([g===1?'single garage':g===2?'double garage':g>2?g+'-car garage':null,ps===1?'1 off-street park':ps>1?ps+' off-street parks':null].filter(Boolean).join(', ')),vid,nm,by,false);
  const L=PRM().filter(r=>r.property_id===pid&&!r.archived_at), heat=[];
  ['Heat pump','Woodburner','Fireplace','Panel heater','Underfloor heating'].forEach(f=>{ const n=L.filter(r=>(r.features||[]).includes(f)).length; if(n===1||(n>1&&f==='Underfloor heating')) heat.push(f.toLowerCase()); else if(n>1) heat.push(n+' '+f.toLowerCase()+'s'); });
  const ins=list('insulation'), gl=list('glazing'), main=ins.filter(x=>['ceiling','underfloor','walls'].includes(x)).map(x=>x==='walls'?'wall':x);
  const parts=[and(heat),ins.includes('none seen')?'no insulation seen':main.length?and(main)+' insulation':ins.includes('partial')?'partial insulation':null,gl.length?and(gl)+' glazing':null].filter(Boolean);
  fvDerive(pid,'pHeat',cap(parts.join('; ')),vid,nm,by,false); }
// one chattels list (031 section 4b): the first visit's lists fill an unsigned draft agreement's chattels and the file; Tim's later edit
// on the draft wins and comes back to the lists; no loops
const fvChosen=(pid,k)=>{ const c=PRF().find(x=>x.property_id===pid&&x.key===k); return c?FV().find(f=>f.id===c.value_id)||null:null; };
function fvChattelsProfile(pid,vid,by){ const ag=window.FVC.chattelsAgreement((fvChosen(pid,'chattels_std')||{}).value,(fvChosen(pid,'chattels_featured')||{}).value,(fvChosen(pid,'chattels_removed')||{}).value);
  const first=FV().filter(f=>f.property_id===pid&&f.source_ref===vid&&/^chattels_/.test(f.key)).map(f=>f.recorded_at).sort()[0]||'';
  ['chattels','chatOther'].forEach(k=>{ const v=ag[k], cv=fvChosen(pid,k);
    if(cv&&cv.source==='agreement'&&cv.recorded_at>first){ if(!jblank(v)) profileRecord(pid,k,v,'tim',vid,lwToday(),'First visit chattels',null,by,'never'); return; }
    if(jblank(v)||(Array.isArray(v)&&!v.length)){ fvClear(pid,k,vid,'First visit chattels',by); return; }
    const id=fvRecord(pid,k,v,vid,'First visit chattels',by); if(PRF().some(x=>x.property_id===pid&&x.key===k&&x.value_id===id)) profileSyncDraft(pid,k); }); }
function fvChattelsFromAgreement(ag){ const pid=ag.property_id, std=(fvChosen(pid,'chattels_std')||{}).value||[], feat=(fvChosen(pid,'chattels_featured')||{}).value||[], rem=(fvChosen(pid,'chattels_removed')||{}).value||[], ach=(ag.answers||{}).chattels;
  if(!Array.isArray(ach)||!(std.length+feat.length)) return; const F=window.FVC, sorted=x=>JSON.stringify(x.slice().sort());
  if(sorted(F.chattelsAgreement(std,feat,rem).chattels)===sorted(ach)) return;
  const inv={}; Object.entries(F.CHATTEL_MAP).forEach(([k,v])=>{ inv[v]=k; }); const STD=['Fixed floor coverings','Blinds','Curtains','Light fittings','Stove','Rangehood','Dishwasher','Heat pumps','Extractor fan','Smoke detectors','Garage door remote'];
  const cnt={}; std.concat(feat).forEach(x=>{ cnt[F.chattelRead(x)[0]]=x; });
  const nstd=std.filter(x=>!F.CHATTEL_MAP[F.chattelRead(x)[0]]), nfeat=feat.filter(x=>!F.CHATTEL_MAP[F.chattelRead(x)[0]]);
  ach.forEach(c=>{ const nm=inv[c]||c, x=cnt[nm]||nm; (STD.includes(nm)?nstd:nfeat).push(x); });
  profileRecord(pid,'chattels_std',nstd,'agreement',ag.id,lwToday(),'Agency agreement '+(ag.ref||''),null,'agent','agreement');
  profileRecord(pid,'chattels_featured',nfeat,'agreement',ag.id,lwToday(),'Agency agreement '+(ag.ref||''),null,'agent','agreement'); }
function fvRpc(name,a,me){
  if(offline()) return bad('Failed to fetch');
  if(!me||!AGENTS.includes(me.email)) return bad('Agent only');
  const nrm=x=>String(x||'').replace(/\s+/g,' ').trim().toLowerCase();
  if(name==='agent_fv_start'){ if(!a.p_id) return bad('The visit needs its own key'); const ex=FVT().find(v=>v.id===a.p_id); if(ex) return ok({id:ex.id,property_id:ex.property_id,created_property:false,matched:false,existing:true});
    if(!['address','appointment','nothing'].includes(a.p_from||'nothing')) return bad('Start from an address, an appointment or nothing');
    const pl=a.p_prelisting?(DB.prelistings||[]).find(x=>x.id===a.p_prelisting):null; if(a.p_prelisting&&!pl) return bad('That appointment was not found');
    let pid=null, made=false, matched=false; const addr=String(a.p_address||'').replace(/\s+/g,' ').trim();
    if(a.p_property&&PT().some(p=>p.id===a.p_property)) pid=a.p_property;
    else if(pl&&pl.property_id){ pid=pl.property_id; matched=a.p_property!==pid; }
    else { if(addr.length<3) return bad('Add the address'); const same=PT().find(p=>nrm(p.address)===nrm(addr)); if(same){ pid=same.id; matched=true; } else { const p=newProp(addr); if(a.p_property) p.id=a.p_property; pid=p.id; made=true; } }
    if(pl&&pl.property_id&&pl.property_id!==pid) return bad('That appointment is for another property');
    FVT().push({id:a.p_id,property_id:pid,started_from:a.p_from||'nothing',prelisting_id:pl?pl.id:null,notes:null,decision:null,decision_at:null,next_note:null,started_at:a.p_started_at||now(),created_by:me.email,created_at:now(),updated_at:now()});
    save(); return ok({id:a.p_id,property_id:pid,created_property:made,matched,existing:false}); }
  const v=FVT().find(x=>x.id===(a.p_visit||a.p_id));
  if(name==='agent_tap_extra'){ const it=String(a.p_item||'').replace(/\s+/g,' ').trim(); if(!/^[a-z][a-z_]{1,40}$/.test(a.p_list||'')) return bad('Not a list'); if(!it||it.length>80) return bad('Add up to 80 characters');
    let r=TLE().find(x=>x.list===a.p_list&&nrm(x.item)===nrm(it)); if(a.p_on!==false){ if(!r){ r={id:TLE().length+1,list:a.p_list,item:it,created_by:me.email,created_at:now(),archived_at:null}; TLE().push(r); } else r.archived_at=null; } else if(r) r.archived_at=r.archived_at||now(); save(); return ok(r||null); }
  if(!v) return bad('Visit not found');
  if(name==='agent_fv_set'){ const p=a.p_patch||{}; if(p.decision&&!['present_now','book'].includes(p.decision)) return bad('Choose present now or book the presentation');
    if('notes' in p) v.notes=p.notes||null; if('decision' in p){ if((p.decision||null)!==v.decision) v.decision_at=p.decision?now():null; v.decision=p.decision||null; } if('next_note' in p) v.next_note=p.next_note||null; v.updated_at=now(); save(); return ok(Object.assign({},v)); }
  if(name==='agent_fv_person'){ const nm=String(a.p_name||'').replace(/\s+/g,' ').trim(), em=String(a.p_email||'').trim().toLowerCase(), ph=String(a.p_phone||'').trim();
    if(em&&!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(em)) return bad('Check the email address');
    let x=FVP().find(f=>f.id===a.p_key); if(x&&x.first_visit_id!==v.id) return bad('That person is on another visit');
    const pp=x&&x.property_person_id?PP().find(r=>r.id===x.property_person_id):null; let ppid=null;
    const other=pp&&pp.role!=='former'&&em&&!pp.email?PP().find(r=>r.property_id===pp.property_id&&r.id!==pp.id&&(r.role||'owner')!=='former'&&(r.email||'').toLowerCase()===em):null;
    if(other){ ppid=other.id; if(ph) other.phone=ph;   // the email is already someone else's on this property: that is who this is
      if((pp.name_from||pp.source)==='appraisal'&&!pp.user_id&&!FVP().some(f=>f.property_person_id===pp.id&&f.id!==a.p_key)&&!(DB.offer_signers||[]).some(s=>s.person_id===pp.id)&&!(DB.agreement_people||[]).some(ap=>(DB.agreements||[]).some(g=>g.id===ap.agreement_id&&g.property_id===pp.property_id)&&norm(ap.legal_name)===norm(pp.legal_name))) pp.role='former'; }
    else if(pp&&pp.role!=='former'){ const signed=(DB.agreement_people||[]).some(ap=>ap.signed_at&&(DB.agreements||[]).some(g=>g.id===ap.agreement_id&&g.property_id===pp.property_id)&&((pp.email&&(ap.email||'').toLowerCase()===pp.email.toLowerCase())||norm(ap.legal_name)===norm(pp.legal_name)));
      if(!signed){ if(nm&&(pp.name_from||pp.source)==='appraisal') pp.legal_name=nm; if(em&&!pp.email) pp.email=em; if(ph) pp.phone=ph; pp.updated_at=now(); } ppid=pp.id; }
    else if(nm||em){ const n0=PP().filter(r=>r.property_id===v.property_id).length; ppid=mergePerson(v.property_id,nm,'',em,ph,null,'appraisal');
      if(ppid&&a.p_owner===false&&PP().filter(r=>r.property_id===v.property_id).length>n0){ const r=PP().find(y=>y.id===ppid); if(r.role==='owner') r.role='contact'; } }
    save();   // LW0's trigger: the person record and the property and person link
    const cid=ppid?(PP().find(r=>r.id===ppid)||{}).contact_id||null:null;
    if(!x){ x={id:a.p_key,first_visit_id:v.id,created_at:now()}; FVP().push(x); }
    Object.assign(x,{property_person_id:ppid||x.property_person_id||null,contact_id:cid||x.contact_id||null,decision_maker:a.p_decision_maker==null?null:!!a.p_decision_maker,here:a.p_here!==false,updated_at:now()});
    save(); return ok({key:x.id,property_person_id:x.property_person_id,contact_id:x.contact_id,filed:!!x.property_person_id}); }
  if(name==='agent_fv_answer'){ if(!FVQ.includes(a.p_question)) return bad('Not a question in the bank'); let ref=v.id, cid=null;
    if(a.p_person){ const x=FVP().find(f=>f.id===a.p_person&&f.first_visit_id===v.id); if(!x) return bad('Send the person first'); ref=x.id; cid=x.contact_id; }
    qaPut(a.p_question,v.property_id,cid,a.p_value==null?null:a.p_value,'first_visit',ref,false,me.email); save(); return ok({question:a.p_question,ref}); }
  if(name==='agent_fv_room'){ const r=a.p_room||{}; if(!r.id) return bad('The room needs its own key'); let x=PRM().find(y=>y.id===r.id); if(x&&x.property_id!==v.property_id) return bad('That room is on another property');
    const cls=r.tim_class||null; if(cls&&!ROOM_CLASS.includes(cls)) return bad('Choose bedroom, study, office, living, studio, sleepout or flexible room');
    if(!Array.isArray(r.features||[])) return bad('Check the features');
    if(r.cars!=null&&r.cars!==''&&!(/^\d{1,2}$/.test(String(r.cars))&&+r.cars<=20)) return bad('Cars: a number up to 20');
    const row={base:r.base||'other',label:String(r.label||'').trim().slice(0,60)||'Room',position:+r.position||0,notes:r.notes||null,measurements:r.measurements||null,features:r.features||[],use_now:r.use_now||null,tim_class:cls,tim_note:r.tim_note||null,vendor_view:r.vendor_view||null,photo_keys:r.photo_keys||[],updated_at:now(),updated_by:me.email};
    if('cars' in r) row.cars=r.cars==null||r.cars===''?null:+r.cars;
    if(!x){ x=Object.assign({id:r.id,property_id:v.property_id,first_visit_id:v.id,created_by:me.email,created_at:now(),archived_at:null},row); PRM().push(x); } else Object.assign(x,row);
    x.archived_at=r.archived?(x.archived_at||now()):null; fvRoomsProfile(v.property_id,v.id,me.email); save(); return ok(Object.assign({},x)); }
  if(name==='agent_fv_fact'){ if(a.p_key==='pBed') return bad('Bedrooms come only from your call on each room'); if(!FV_FACTS.includes(a.p_key)) return bad('Not a fact the first visit records');
    let val=a.p_value; if(typeof val==='number') val=String(val);
    const own=on=>{ if(!FV_DERIVED.includes(a.p_key)) return; v.own_counts=(v.own_counts||[]).filter(k=>k!==a.p_key).concat(on?[a.p_key]:[]); };
    if(jblank(val)||(Array.isArray(val)&&!val.length)||(typeof val==='string'&&!val.trim())){ const ours=fvClear(v.property_id,a.p_key,v.id,'First visit',me.email); own(false);
      if(a.p_key.startsWith('chattels_')) fvChattelsProfile(v.property_id,v.id,me.email);
      if(FV_DERIVED.includes(a.p_key)&&PRM().some(r=>r.property_id===v.property_id)) fvRoomsProfile(v.property_id,v.id,me.email);
      else if(['cladding','roofing','insulation','glazing','garaging','parking_spaces'].includes(a.p_key)) fvCompose(v.property_id,v.id,me.email);
      save(); return ok({key:a.p_key,cleared:ours}); }
    const vid=fvRecord(v.property_id,a.p_key,val,v.id,'First visit',me.email); own(true);
    if(a.p_key.startsWith('chattels_')) fvChattelsProfile(v.property_id,v.id,me.email);
    if(['cladding','roofing','insulation','glazing','garaging','parking_spaces'].includes(a.p_key)) fvCompose(v.property_id,v.id,me.email); save();
    return ok({key:a.p_key,value_id:vid,chosen:PRF().some(x=>x.property_id===v.property_id&&x.key===a.p_key&&x.value_id===vid)}); }
  return bad('unknown rpc '+name); }
function sharedRpc(name,a,me){
  const agent=me&&AGENTS.includes(me.email);
  if(name==='my_property_profile'){ if(!propParty(a.p_property)) return bad('Not found'); return ok({property_id:a.p_property,facts:profileRead(a.p_property,true)}); }
  if(!agent) return bad('Agent only');
  if(name==='agent_property_profile') return ok({property_id:a.p_property,facts:profileRead(a.p_property,false)});
  if(name==='agent_profile_choose'){ const f=FV().find(x=>x.id===a.p_value_id&&x.property_id===a.p_property&&x.key===a.p_key); if(!f||f.value==null) return bad('That value is not on this property');
    const c=PRF().find(x=>x.property_id===a.p_property&&x.key===a.p_key), n={property_id:a.p_property,key:a.p_key,value_id:f.id,chosen_by:'profile',chosen_at:stamp(),ticked:true,ticked_at:now(),ticked_by:me.email}; if(c) Object.assign(c,n); else PRF().push(n);
    profileWriteBack(a.p_property,a.p_key,f.value); profileSyncDraft(a.p_property,a.p_key); save(); return ok({property_id:a.p_property,facts:profileRead(a.p_property,false)}); }
  if(name==='agent_profile_tick'){ PRF().filter(x=>x.property_id===a.p_property&&(!a.p_keys||a.p_keys.includes(x.key))).forEach(x=>{ x.ticked=!!a.p_on; x.ticked_at=a.p_on?now():null; x.ticked_by=a.p_on?me.email:null; }); save(); return ok({property_id:a.p_property,facts:profileRead(a.p_property,false)}); }
  if(name==='agent_profile_set'){ if(!PROFILE_KEYS.includes(a.p_key)) return bad('Not a property fact'); if(jblank(a.p_value)){ // Tim cleared it on the file: his empty entry is chosen (not ticked), so no later source fills it by itself
      profileWriteBack(a.p_property,a.p_key,null); const row={id:uid(),property_id:a.p_property,key:a.p_key,value:null,display:null,source:'tim',source_name:'Tim',source_ref:null,as_of:lwToday(),recorded_at:stamp(),recorded_by:me.email}; FV().push(row);
      const c=PRF().find(x=>x.property_id===a.p_property&&x.key===a.p_key), n={property_id:a.p_property,key:a.p_key,value_id:row.id,chosen_by:'profile',chosen_at:stamp(),ticked:false,ticked_at:null,ticked_by:null}; if(c) Object.assign(c,n); else PRF().push(n);
      save(); return ok({property_id:a.p_property,facts:profileRead(a.p_property,false)}); }
    { const vid=profileRecord(a.p_property,a.p_key,a.p_value,'tim',null,lwToday(),'Tim',null,me.email,'tim'); const c=PRF().find(x=>x.property_id===a.p_property&&x.key===a.p_key&&x.value_id===vid); if(c){ c.chosen_by='profile'; c.chosen_at=stamp(); } }
    profileWriteBack(a.p_property,a.p_key,jblank(a.p_value)?null:a.p_value); save(); return ok({property_id:a.p_property,facts:profileRead(a.p_property,false)}); }
  if(name==='agent_person_link_resolve'){ const l=PLK().find(x=>x.id===a.p_link); if(!l) return bad('Not found'); if(!l.doubt) return bad('Nothing to check here');
    let said=null; if(a.p_same){ if(!l.doubt_contact_id) return bad('There is no other person to join this to');
      const old=l.contact_id, to=l.doubt_contact_id; l.contact_id=to;
      // the old record's ways to reach them come across, a found one still marked found (059)
      CM().filter(m=>m.contact_id===old).forEach(m=>{ if(!CM().some(x=>x.contact_id===to&&x.kind===m.kind&&x.value_norm===m.value_norm)) CM().push(Object.assign({},m,{id:uid(),contact_id:to,is_primary:false})); });
      // the working lists follow (never a signed row)
      if(l.source==='property_people') PP().filter(x=>x.id===l.source_id&&x.contact_id===old).forEach(x=>{ x.contact_id=to; });
      if(l.source==='agreement_people') (DB.agreement_people||[]).filter(x=>x.id===l.source_id&&!x.signed_at&&x.contact_id===old).forEach(x=>{ x.contact_id=to; });
      if(l.source==='prelisting') QA().filter(x=>x.source==='questionnaire'&&x.source_ref===l.source_id&&x.contact_id===old).forEach(x=>{ x.contact_id=to; });
      // 061: a lead's doubt: the lead, its person on it, its steps and its touches move to the person on record
      if(l.source==='lead'||l.source==='lead_person') leadPersonJoin(l.source==='lead'?l.source_id:((DB.lead_people||[]).find(x=>x.id===l.source_id)||{}).lead_id,old,to);
      if(l.property_id&&l.role){ if(!CPL().some(x=>x.contact_id===to&&x.property_id===l.property_id&&x.role===l.role)) CPL().push({id:uid(),contact_id:to,property_id:l.property_id,role:l.role,is_current:true,started_on:now().slice(0,10),ended_on:null,source:l.source,created_at:now(),updated_at:now()});
        if(!PLK().some(x=>x.contact_id===old&&x.property_id===l.property_id&&x.role===l.role)) CPL().filter(x=>x.contact_id===old&&x.property_id===l.property_id&&x.role===l.role).forEach(x=>{ x.is_current=false; x.ended_on=x.ended_on||now().slice(0,10); }); }
      if(personCarryNo(old,to,me.email)) said={emails_no:true};   // 083: before the newer one is archived, or when it stays
      if(!PLK().some(x=>x.contact_id===old)&&!(DB.aml_files||[]).some(x=>x.contact_id===old)){ const c=CT().find(x=>x.id===old); if(c){ c.archived_at=now(); c.status='archived'; } CPL().filter(x=>x.contact_id===old).forEach(x=>{ x.is_current=false; });
        // 083: the kept one's own question about the archived record is answered; any other question about it asks about the kept one
        PLK().filter(x=>x!==l&&x.doubt&&x.doubt_contact_id===old).forEach(x=>{ Object.assign(x,x.contact_id===to?{matched_by:'tim',doubt:null,doubt_contact_id:null,resolved_at:now(),resolved_by:me.email}:{doubt_contact_id:to},{updated_at:now()}); }); } }
    Object.assign(l,{matched_by:'tim',doubt:null,doubt_contact_id:null,resolved_at:now(),resolved_by:me.email}); save(); return ok(said?Object.assign({},l,{said}):l); }
  return bad('unknown '+name); }
save();   // LW0 backfill on load, like the migration
const S = JSON.parse(localStorage.getItem('mocksession')||'null');
// who may read a property, like is_property_party() in migration 002: an owner still on it, a party to its live agreement, or the contact of this round's open pre-listing
// is_party(): a person on the agreement, by user id only (an email match is not enough)
const partyOf=aid=>{ const me=S&&S.user; return !!me&&(DB.agreement_people||[]).some(p=>p.agreement_id===aid&&p.user_id===me.id); };
const AG_TABLES=['agreement_people','signatures','property_forms','form_signatures','guide_receipts','lawyer_links','cancellation_requests','agreement_variations','variation_signatures','prior_agency_notices'];
function propParty(pid){ const me=S&&S.user; if(!me) return false; const em=(me.email||'').toLowerCase(), p=PT().find(x=>x.id===pid);
  return PP().some(x=>x.property_id===pid&&(x.role||'owner')!=='former'&&(x.user_id===me.id||(x.email&&x.email.toLowerCase()===em)))
    ||(DB.agreements||[]).some(a=>a.property_id===pid&&!['ended','cancelled'].includes(a.status)&&partyOf(a.id))
    ||(DB.prelistings||[]).some(l=>l.property_id===pid&&l.status!=='closed'&&(!p||!p.cycle_at||l.created_at>=p.cycle_at)&&(l.user_id===me.id||(l.contact_email||'').toLowerCase()===em)); }
// translations (migration 008): a visitor or vendor reads approved text only, and plans and variations only when they are theirs
const ZERO='00000000-0000-0000-0000-000000000000';
function trVisible(r){ if(r.status!=='approved') return false; if(r.scope==='screens'||r.scope==='guide') return true; const me=S&&S.user; if(!me) return false;
  if(r.scope==='plan') return (DB.prelistings||[]).some(l=>l.id===r.ref&&l.status!=='closed'&&(l.user_id===me.id||(l.contact_email||'').toLowerCase()===(me.email||'').toLowerCase()));
  if(r.scope==='variation'){ const v=(DB.agreement_variations||[]).find(x=>x.id===r.ref); return !!v&&v.status!=='draft'&&partyOf(v.agreement_id); } return false; }
function logCall(k){ try{ const l=JSON.parse(localStorage.getItem('callLog')||'[]'); l.push(k); localStorage.setItem('callLog',JSON.stringify(l)); }catch(_){} }
// localStorage mockLogUrl = '1': every value the real client would put in a request's URL is kept in mockUrlArgs (a REST filter's column
// and value, and an rpc called with { get: true }, whose arguments go in the query string), for a test to check nothing private is in one
function urlArg(t,k,v){ try{ if(localStorage.getItem('mockLogUrl')!=='1') return; const l=JSON.parse(localStorage.getItem('mockUrlArgs')||'[]'); l.push({t,k,v}); localStorage.setItem('mockUrlArgs',JSON.stringify(l)); }catch(_){} }
function q(table){ logCall('from:'+table);
  let rows=null, op='select', payload=null, filters=[], single=false, sel='*', order=null, orders=null, wantSel=false;
  const b={
    select(c){ if(op==='select'){sel=c||'*';} else wantSel=true; return b;},
    insert(p){op='insert';payload=p;return b;}, update(p){op='update';payload=p;return b;}, delete(){op='delete';return b;},
    eq(k,v){urlArg(table,k,v);filters.push(r=>r[k]===v);return b;}, neq(k,v){urlArg(table,k,v);filters.push(r=>r[k]!==v);return b;}, gt(k,v){urlArg(table,k,v);filters.push(r=>r[k]>v);return b;}, gte(k,v){urlArg(table,k,v);filters.push(r=>r[k]>=v);return b;}, lt(k,v){urlArg(table,k,v);filters.push(r=>r[k]<v);return b;}, is(k,v){urlArg(table,k,v);filters.push(r=>(v===null?r[k]==null:r[k]===v));return b;}, in(k,vs){urlArg(table,k,vs);filters.push(r=>vs.includes(r[k]));return b;},
    order(k,o){order=[k,o&&o.ascending===false?-1:1]; (orders||=[]).push(order); return b;}, limit(){return b;}, single(){single=true;return b;},
    then(res,rej){ if(localStorage.getItem('trHang')==='1'&&table==='user_language') return;
      // localStorage mockReadDelay = "table:ms": reading that table answers that much later (a slow read, to see what a page does when he has moved on)
      if(op==='select'){ const rd=String(localStorage.getItem('mockReadDelay')||'').split(':'); if(rd[0]===table&&+rd[1]){ setTimeout(()=>{ try{ res(run()); }catch(e){ res({data:null,error:{message:e.message}}); } },+rd[1]); return; } }
      // 066: mockTickOffline = the update that only ticks a comparison is lost (no signal), while every other update goes through
      if(table==='appraisal_comps'&&op==='update'&&payload&&payload.compare_ticked===true&&Object.keys(payload).length===1&&localStorage.getItem('mockTickOffline')==='1'){ res({data:null,error:{message:'Failed to fetch'}}); return; }
      // 066: mockCompDelay = ms a comparable's update takes to answer (written when it answers), to see a tap made while one is saving
      // mockCompFormDelay = more ms for the Edit form's own update (the one that carries the address), so it answers after a tap sent later
      const cd=table==='appraisal_comps'&&op==='update'?(+localStorage.getItem('mockCompDelay')||0)+(payload&&'address' in payload?+localStorage.getItem('mockCompFormDelay')||0:0):0; if(cd){ setTimeout(()=>{ try{ res(run()); }catch(e){ res({data:null,error:{message:e.message}}); } },cd); return; }
      try{ res(run()); }catch(e){ res({data:null,error:e.code?{message:e.message,code:e.code}:{message:e.message}}); } }   // the database's code comes with its words, as PostgREST sends it
  };
  function run(){
    // localStorage mockFailTable = a table name: reading it fails, as with a dropped connection or a database error
    if(op==='select'&&localStorage.getItem('mockFailTable')===table) throw new Error('Failed to fetch');
    // localStorage mockFailWrite = a table name: writing to it fails, as with no signal
    if(op!=='select'&&localStorage.getItem('mockFailWrite')===table) throw new Error('Failed to fetch');
    // localStorage mockFailWriteCol = "table.column": only an update that sets that column fails (a save that fails part way)
    if(op==='update'&&payload){ const fc=String(localStorage.getItem('mockFailWriteCol')||'').split('.'); if(fc[0]===table&&fc[1]&&(fc[1] in payload)) throw new Error('Failed to fetch'); }
    // 026: the views of what stands (read only; security invoker, so the same rules as the tables they read)
    // migration 032: appraisal views are Tim's alone (is_agent() select, insert and update); nobody deletes a row. Row level security answers
    // someone signed in who isn't Tim with nothing and no error (a read, a change), and refuses only what they add; signed out is refused
    if(table==='appraisal_views'&&(op==='delete'||!(S&&S.user))) throw new Error('permission denied for table appraisal_views');
    if(table==='appraisal_views'&&!isAgentMe()){ if(offline()) throw new Error('Failed to fetch'); if(op==='insert') throw new Error('new row violates row-level security policy for table "appraisal_views"'); return {data:single?undefined:[],error:single?{message:'not found'}:null}; }
    // 058: record_shelf: Tim reads it; only the agent_*_shelve functions write it; a vendor sees none of it
    // 058 removed_file_guard: a file in Removed takes no new first visit, check, appraisal, agreement or Questions before we meet
    if(op==='insert'&&['first_visits','property_inspections','appraisal_views','agreements','prelistings'].includes(table)&&(Array.isArray(payload)?payload:[payload]).some(x=>x&&x.property_id&&propRemoved(x.property_id))) throw new Error('This property file is in Removed. Bring it back first');
    if(table==='doubles_told_apart'){ if(op!=='select') throw new Error('permission denied for table doubles_told_apart'); if(!isAgentMe()) return {data:single?undefined:[],error:single?{message:'not found'}:null}; }   // 097
    if(op==='insert'&&table==='property_documents'){ const s=(DB.record_shelf||[]).find(x=>x.kind==='property'&&(x.kept||{}).joined_to&&(Array.isArray(payload)?payload:[payload]).some(d=>d&&d.property_id===x.record_id)); if(s) throw new Error('This property file was joined to '+(s.kept.joined_address||'another one')+'. Add it there'); }   // 097
    if(table==='record_shelf'){ if(op!=='select') throw new Error('permission denied for table record_shelf'); if(!isAgentMe()) return {data:single?undefined:[],error:single?{message:'not found'}:null}; }
    // migration 034: guard_appraisal_view (a sent row never changes; 'sent' only by sending; the wording guard on every insert and
    // on any update of title, sections, fields or setup) and the five new agent-only tables with their guards
    if(table==='appraisal_views'&&(op==='insert'||op==='update')) avGuard(op,payload,op==='update'?(DB.appraisal_views||[]).filter(r=>filters.every(f=>f(r))):[]);
    if(['site_profile','contact_messages'].includes(table)){ const r0=siteTable(table,op,single); if(r0) return r0; }
    // 048: appraisal templates: Tim reads them; only the functions write; seeded as the migration seeds them
    if(table==='appraisal_templates'){ tplSeed(); if(!isAgentMe()){ if(op==='select') return {data:single?undefined:[],error:single?{message:'not found'}:null}; throw new Error('permission denied for table appraisal_templates'); }
      if(op!=='select') throw new Error('permission denied for table appraisal_templates'); }
    if(LW3C_TABLES.includes(table)){ const r0=lw3cTable(table,op,payload,(DB[table]||=[]).filter(r=>filters.every(f=>f(r))),single); if(r0) return r0; }
    const T=LIVE_VIEWS[table]?LIVE_VIEWS[table]():(DB[table]||=[]);
    // photos and documents (migration 016): vendors see none of it; guard_property_document() on every write
    // 063: a delete sees its rows too (a person's file has its own words)
    if(['property_documents','property_document_events','repo_kinds'].includes(table)){ const r0=repoTable(table,op,payload,op==='update'||op==='delete'?T.filter(r=>filters.every(f=>f(r))):[],single); if(r0) return r0; }
    // after signing (migrations 009 and 010): these tables are for the agent only. A vendor sees and writes nothing; nobody writes the
    // stage record directly (agent_set_stage does) or removes a row from any of them.
    // migration 018: nobody but Tim reads the offer tables, nobody writes them directly, and an offer from the form changes only through the agent_offer_* functions
    if((OFFER_TABLES.includes(table)||table==='property_offers')&&!(S&&S.user)) throw new Error('permission denied for table '+table);
    if(OFFER_TABLES.includes(table)&&op!=='select') throw new Error('permission denied for table '+table);
    if(table==='offer_signers'&&op==='select'&&(sel==='*'||/token_hash|code_hash|session_hash|code_tries|codes_window_at|session_expires_at/.test(sel))) throw new Error('permission denied for table offer_signers');   // column privileges (020)
    // column privileges on offer_settings (018, 024, 025): a named column outside the grants is refused (never the salt)
    if(table==='offer_settings'&&op==='select'){ const ok_=['id','ks_warn_working_days','ai_daily_cap','updated_by','updated_at','resign_every_round','link_changes_default','agent_phone','agent_email']; const cols=String(sel||'*').split(',').map(x=>x.trim());
      if(cols[0]!=='*'&&cols.some(c=>!ok_.includes(c))) throw new Error('permission denied for table offer_settings'); OSET(); }   // named columns only ('*' as before: the policy then decides)
    if(table==='offer_terms'&&op==='select') OTERMS();
    if(table==='property_offers'&&op==='insert'&&(Array.isArray(payload)?payload:[payload]).some(x=>x&&((x.source||'manual')!=='manual'||x.submission||x.details))) throw new Error('Offers from the form are only added through the form');
    if(table==='property_offers'&&op==='update'&&(DB.property_offers||[]).some(r=>filters.every(f=>f(r))&&(r.source||'manual')!=='manual')&&Object.keys(payload||{}).some(k=>!['notes','expires_at'].includes(k))) throw new Error('Offers from the form are changed through the Offers tile, so there is a record');
    if(table==='property_offers'&&op==='update'&&['submission','details','suspected_spam','source'].some(k=>k in (payload||{}))) throw new Error('Offers from the form are only added through the form');
    // 028: nobody writes the shared records directly (the triggers and the agent_profile_* functions do); vendors read their own
    // profile only through my_property_profile here (the vendor policies on the live tables are checked in the rollback test)
    if(SHARED_TABLES.includes(table)&&op!=='select') throw new Error('permission denied for table '+table);
    // 059: the lead tables: Tim reads them; only the agent_lead_* functions write; vendors see nothing. A property is made profile only
    // only by a lead (profile_only_guard), and a file is never made profile only.
    if(LEAD_TABLES.includes(table)){ if(op!=='select') throw new Error('permission denied for table '+table); if(!isAgentMe()) return {data:single?undefined:[],error:single?{message:'not found'}:null}; }
    // 073: the timeline tables: Tim reads them; only the agent_timeline_* functions write; a seller reads none (vendor_timeline_read is theirs)
    if(TL_TABLES.includes(table)){ if(op!=='select') throw new Error('permission denied for table '+table); if(!isAgentMe()) return {data:single?undefined:[],error:single?{message:'not found'}:null}; tlSync(); if(table==='timeline_templates') TLG(); }
    if(table==='campaign_calendars') throw new Error('permission denied for table campaign_calendars');   // 098: the calendar links' keys, read by nobody
    if(BD_TABLES.includes(table)){ if(op!=='select') throw new Error('permission denied for table '+table); if(!isAgentMe()) return {data:single?undefined:[],error:single?{message:'not found'}:null}; }   // 085: Buyer development
    if(table==='properties'&&op==='insert'&&(Array.isArray(payload)?payload:[payload]).some(x=>x&&x.profile_only)) throw new Error('Only a lead makes a property profile only');
    if(table==='properties'&&op==='update'&&payload&&payload.profile_only===true) throw new Error("A property file can't be made profile only");
    if(AGENT_ONLY.includes(table)){ const vendor=S&&S.user&&!AGENTS.includes(S.user.email); if(vendor){ if(op==='select') return {data:single?undefined:[],error:single?{message:'not found'}:null}; throw new Error('new row violates row-level security policy for table "'+table+'"'); }
      if(op==='delete'||(table==='property_events'&&op!=='select')) throw new Error('permission denied for table '+table); }
    if((op==='insert'||op==='update'||op==='delete')&&['translations','translation_log','user_language','translation_sets'].includes(table)) throw new Error('new row violates row-level security policy for table "'+table+'"');
    // property inspections (migration 012): Tim reads them; nobody writes them directly (the agent_inspection_* functions do); vendors see none.
    // With localStorage mockOffline = '1' the inspection calls fail as they would with no signal.
    if(table==='property_inspections'){ if(offline()) throw new Error('Failed to fetch'); if(op!=='select') throw new Error('permission denied for table property_inspections'); if(!(S&&S.user&&AGENTS.includes(S.user.email))) return {data:single?undefined:[],error:single?{message:'not found'}:null}; }
    if(table==='council_lookups'||table==='council_use_log') { const r0=councilTable(op); if(r0) return r0; }
    if(table==='properties'&&op==='insert'&&(Array.isArray(payload)?payload:[payload]).some(x=>x&&(!jblank(x.found)||!jblank(x.provenance)))) throw new Error('Public record values are only saved with Use these');
    // guard_form_checks (after guard_form, as triggers fire in name order): a direct write can't add a declaration with answers, change what one says, change a form to or from one, or remove one
    if(table==='property_forms'&&op==='insert'){ (Array.isArray(payload)?payload:[payload]).forEach(x=>{ if(x&&x.kind==='vendor_declaration'&&!jblank(x.data)) throw new Error('Only the vendors fill in their declaration'); }); }
    if(table==='property_forms'&&op==='update'){ (DB.property_forms||[]).filter(r=>filters.every(f=>f(r))).forEach(r=>{ guard(table,r,payload); if('kind' in payload&&payload.kind!==r.kind&&[payload.kind,r.kind].includes('vendor_declaration')) throw new Error('Only the vendors fill in their declaration'); if(r.kind==='vendor_declaration'&&'data' in payload&&!same(payload.data,r.data)) throw new Error('Only the vendors fill in their declaration'); }); }
    if(table==='property_forms'&&op==='delete'&&(DB.property_forms||[]).some(r=>filters.every(f=>f(r))&&r.kind==='vendor_declaration'&&!(DB.form_signatures||[]).some(x=>x.form_id===r.id))) throw new Error("The Vendor Declaration is the vendors' own record, so it can't be removed here");
    if(op==='insert'){ const arr=(Array.isArray(payload)?payload:[payload]).map(p=>{const r=Object.assign({id:uid(),created_at:now(),updated_at:now()},p); if(table==='agreements'){r.ref=r.ref||'MRE-2026-'+(1001+T.length); r.status=r.status||'draft'; r.config=r.config||{}; r.answers=r.answers||{}; r.legal=r.legal||{}; r.agreement_version='v3.15-26102026';} if(table.endsWith('events')) r.at=now(); if(table==='signatures') r.signed_at=now(); if(table==='agreement_variations'){r.status='draft';} if(table==='prelistings'){r.status=r.status||'appraisal';r.answers=r.answers||{};r.plan=r.plan||{}; if(!r.property_id){ const p=newProp(r.address); r.property_id=p.id; } mergePerson(r.property_id,r.contact_name,'',r.contact_email,'',null,'appraisal'); }
      if(table==='agreements'&&!r.property_id){ const p=newProp(r.address); p.title_ref=(r.config||{}).title||null; p.owners_on_title=(r.config||{}).owners||null; r.property_id=p.id; }
      if(table==='agreements') apprLinkGuard(null,r);
      if(table==='property_forms'&&(r.status==='signed'||r.signed_at||r.countersigned_at||r.document_id||r.filing_at)) throw new Error('A document is only signed or filed by signing it'); if(table==='property_forms'&&r.kind==='vendor_declaration') r.data=inspPrefill(r.property_id,r.data||{}); if(table==='property_people'){ r.role=r.role||'owner'; r.name_from=r.name_from||r.source; } if(table==='properties'){ r.ownership=r.ownership||{}; r.description=r.description||{}; r.disclosures=r.disclosures||{}; r.stage=r.stage||'appraisal'; r.stage_at=now(); } if(table==='appraisal_comps') slCompHook(r,null); T.push(r); if(table==='appraisal_media') fsMediaHook(r); if(table==='market_sales') fsSoldHook(r); if(table==='agreements') syncAgreement(r); if(table==='prelistings') syncPrelisting(r); if(table==='agreement_people') personSync(r); return r;}); save(); return {data: single?arr[0]:arr, error:null}; }
    let out=T.filter(r=>filters.every(f=>f(r)));
    if(table==='property_documents'&&op==='select'&&isAgentMe()) out=out.filter(r=>!r.property_id||!propRemoved(r.property_id));   // 096 pd_agent_not_removed
    if(table==='properties'&&isAgentMe()) out=out.filter(r=>!propRemoved(r.id));   // 058 prop_agent_not_removed: a file in Removed is out of Tim's own reads (so he can't change it directly either)
    if(op==='select'&&S&&S.user&&!AGENTS.includes(S.user.email)){ if(table==='properties') out=out.filter(r=>propParty(r.id)); if(table==='property_people') out=out.filter(r=>(r.role||'owner')!=='former'&&propParty(r.property_id));
    if(table==='agreements') out=out.filter(r=>partyOf(r.id)); if(AG_TABLES.includes(table)) out=out.filter(r=>partyOf(r.agreement_id));
    if(table==='prelistings') out=out.filter(r=>r.status!=='closed'&&(r.user_id===S.user.id||(r.contact_email||'').toLowerCase()===(S.user.email||'').toLowerCase()));
    if(table==='translations') out=out.filter(trVisible); if(table==='translation_log') out=[]; if(table==='user_language') out=out.filter(r=>r.user_id===S.user.id); }   // row level security for vendors (migrations 001, 002 and 008)
    if(op==='select'&&!(S&&S.user)){ if(table==='translations') out=out.filter(trVisible); else if(['user_language','translation_log'].includes(table)) out=[]; }
    if(op==='update'){ out.forEach(r=>{ if(table==='aml_files'&&r.locked_at&&payload.data) throw new Error('locked'); guard(table,r,payload); const old=JSON.parse(JSON.stringify(r)); Object.assign(r,payload,{updated_at:now()}); if(table==='appraisal_comps') slCompHook(r,old); if(table==='market_sales'&&['listing_id','address','suburb','sold_on'].some(k=>k in payload)) fsSoldHook(r,true); if(table==='agreements') syncAgreement(r,old); if(table==='prelistings') syncPrelisting(r,old); if(table==='agreement_people') personSync(r,old); if(table==='aml_files'&&payload.locked_at){ const p=DB.agreement_people.find(x=>x.id===r.person_id); if(p)p.id_verified_at=payload.locked_at; } }); save(); return {data:out,error:null}; }
    if(op==='delete'){ if(['form_signatures','guide_receipts','signatures'].includes(table)&&out.length) return {data:null,error:{message:'Records in '+table+' cannot be changed or deleted'}}; if(table==='property_forms'&&out.some(r=>(DB.form_signatures||[]).some(x=>x.form_id===r.id))) return {data:null,error:{message:"This document has been signed, so it can't be removed"}}; if(table==='agreement_people') out.forEach(personGone); DB[table]=(DB[table]||[]).filter(r=>!out.includes(r)); save(); return {data:wantSel?JSON.parse(JSON.stringify(out)):null,error:null}; }   // .select() after a delete: the rows that really went
    out=out.map(r=>{ const c=Object.assign({},r); if(table==='appraisal_snapshots'&&sel!=='*'){ if(sel.includes('valid_until:content->>valid_until')) c.valid_until=(r.content||{}).valid_until??null; if(!sel.split(',').includes('content')) delete c.content; }   // 074: the date read out of the sealed content; the content itself only when asked for
      if(sel.includes('agreement_people(')) c.agreement_people=DB.agreement_people.filter(p=>p.agreement_id===r.id); if(table==='properties'){ if(sel.includes('property_people(')) c.property_people=PP().filter(x=>x.property_id===r.id); if(sel.includes('agreements(')) c.agreements=(DB.agreements||[]).filter(x=>x.property_id===r.id); if(sel.includes('prelistings(')) c.prelistings=(DB.prelistings||[]).filter(x=>x.property_id===r.id); } return c;});
    if(orders&&orders.length>1) out.sort((a,b)=>{ for(const [k,d] of orders){ if(a[k]===b[k]||(a[k]==null&&b[k]==null)) continue; return (a[k]>b[k]?1:-1)*d; } return 0; });   // .order('a').order('b') sorts by a, then b, as the database does
    else if(order) out.sort((a,b)=>(a[order[0]]>b[order[0]]?1:-1)*order[1]);
    return {data: single?out[0]:out, error: single&&!out[0]?{message:'not found'}:null};
  }
  return b;
}
const AGENTS=['hello@timmcguire.co.nz'].concat((()=>{ try{ return JSON.parse(localStorage.getItem('mockAgents')||'[]'); }catch(_){ return []; } })());   // mockAgents: more agent sign-ins for a test
const offline=()=>{ try{ return localStorage.getItem('mockOffline')==='1'||navigator.onLine===false; }catch(_){ return false; } };
// property inspections (mirrors migrations/012_property_inspection.sql)
const PI=()=>(DB.property_inspections||=[]);
const DECL_KEYS=['pegs','unpaid','history','meth','chattels','repairs','faults','era','wt','dux','asbestos','pipes','reno','consents','lim','claims','reports','hazard','water','sewer','storm','power','internet','insulation','glazing','hai','burner','tenanted'];
const NOTE_KEYS=['outside','structure','inside','services','history','tenancy'];
// jblank and pickKeep are function declarations so the backfill near the top (syncAgreement) can use them as the mock loads
function jblank(v){ return v==null||v===''||(Array.isArray(v)&&!v.length)||(typeof v==='object'&&!Array.isArray(v)&&!Object.keys(v).length); }
// compared by value with key order not mattering, as Postgres compares jsonb
function canon(x){ return Array.isArray(x)?'['+x.map(canon).join(',')+']':(x&&typeof x==='object')?'{'+Object.keys(x).sort().map(k=>JSON.stringify(k)+':'+canon(x[k])).join(',')+'}':JSON.stringify(x??null); }
function same(a,b){ return canon(a??null)===canon(b??null); }
// decl_same(): two Vendor Declaration answers by value (choice and details); the tenancy answer is a plain value
const declSame=(x,y)=>(isObj(x)||isObj(y))?((isObj(x)?x.a:null)||'')===((isObj(y)?y.a:null)||'')&&((isObj(x)?x.d:null)||'')===((isObj(y)?y.d:null)||''):same(x,y);
const isObj=x=>!!x&&typeof x==='object'&&!Array.isArray(x);
const confirmed=(chk,k)=>isObj(chk)&&isObj(chk[k]);   // is_confirmed(): a {by, name, at} written by vendor_form_save
const stampTs=t=>typeof t==='string'&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(t)&&!isNaN(Date.parse(t))?Date.parse(t):null;
const nzDay=iso=>new Date(iso).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
function pickKeep(cur,j){ const o={}; Object.entries(j||{}).forEach(([k,v])=>{ if(!(jblank(v)&&!jblank((cur||{})[k]))) o[k]=v; }); return o; }   // pick_keep()
function mergeDecl(d,i){ d=JSON.parse(JSON.stringify(isObj(d)?d:{}));
  let ans=isObj(d.answers)?d.answers:{}, pre=isObj(d.pre)?d.pre:{}, chk=isObj(d.checked)?d.checked:{}, nt=isObj(d.noted)?d.noted:{}; let added=0, updated=0; const kept=[];
  Object.keys(pre).filter(k=>pre[k]==='inspection').forEach(k=>{ if(!(k in i.declaration)&&!confirmed(chk,k)){ if(k==='tenanted') delete d.tenanted; else delete ans[k]; delete pre[k]; delete nt[k]; } });
  Object.entries(i.declaration).forEach(([k,v])=>{ const tims=pre[k]==='inspection'&&!confirmed(chk,k);
    if(k==='tenanted'){ const cur=d.tenanted; if(jblank(cur)||tims){ if(jblank(cur)) added++; else if(cur!==v.a) updated++; d.tenanted=v.a; pre[k]='inspection'; nt[k]=v.a; delete chk[k]; } else if(cur!==v.a) kept.push({k,vendor:{a:cur},inspection:v}); return; }
    const cur=ans[k], empty=jblank(cur)||(jblank(cur.a)&&!(cur.d||''));
    if(empty||tims){ if(empty) added++; else if(!same(cur,v)) updated++; ans[k]=v; pre[k]='inspection'; nt[k]=v; delete chk[k]; }
    else if((cur.a||'')!==(v.a||'')||(cur.d||'')!==(v.d||'')) kept.push({k,vendor:cur,inspection:v}); });
  Object.assign(d,{answers:ans,pre,noted:nt,checked:chk,insp:{id:i.id,on:nzDay(i.started_at),by:'Tim McGuire'}}); if(added+updated) d.complete=false;
  return {data:d,added,updated,kept}; }
// latest_inspection(): the newest inspection of this round, with the declaration merged across all of them (newest answer per question wins)
function latestInsp(pid){ const p=PT().find(x=>x.id===pid)||{}; const L=PI().filter(i=>i.property_id===pid&&(!p.cycle_at||i.started_at>=p.cycle_at)); if(!L.length) return null;
  const newest=L.slice().sort((a,b)=>((a.finished_at||a.updated_at)<(b.finished_at||b.updated_at)?1:-1))[0]; const best={};
  L.forEach(i=>{ const keys=new Set(Object.keys(i.declaration).concat(Object.keys(i.stamps||{}).filter(s=>s.startsWith('d:')).map(s=>s.slice(2))));
    keys.forEach(k=>{ const t=stampTs((i.stamps||{})['d:'+k])??Date.parse(i.updated_at); if(!best[k]||t>best[k].t) best[k]={t,v:i.declaration[k]}; }); });
  const decl={}; Object.entries(best).forEach(([k,x])=>{ if(!jblank(x.v)) decl[k]=x.v; }); return Object.assign({},newest,{declaration:decl}); }
/* like coalesce(new.data,'{}') ? 'insp': the key alone, even when null, means the form already has Tim's notes */
function inspPrefill(pid,data){ if(isObj(data)&&('insp' in data)) return data; const i=latestInsp(pid); return i&&Object.keys(i.declaration).length?mergeDecl(data,i).data:data; }
// guard_form_checks(): on any path but the vendors' own save, an answer that changes loses its confirmation
function clearChanged(oldD,newD){ const oa=isObj((oldD||{}).answers)?oldD.answers:{}, na=isObj(newD.answers)?newD.answers:{}; if(!isObj(newD.checked)) return newD;
  Object.keys(newD.checked).forEach(k=>{ if(k==='tenanted'?!same((oldD||{}).tenanted,newD.tenanted):!same(na[k],oa[k])) delete newD.checked[k]; }); return newD; }
const needsChecks=fm=>{ const d=fm.data||{}, pre=isObj(d.pre)?d.pre:{}; return Object.keys(pre).some(k=>pre[k]==='inspection'&&!confirmed(d.checked,k)); };
// decl_text_keys() and decl_has_answer() (migration 014): an answer with a choice; Unknown is one
const DECL_TEXT=['faults','reno','internet','insulation','glazing'];
const hasAnswer=(k,v)=>k==='tenanted'?['now','will','no'].includes(v):DECL_TEXT.includes(k)?isObj(v)&&String(v.d||'').trim()!=='':isObj(v)&&['yes','no','unknown'].includes(v.a);
const needsAnswers=fm=>{ const d=fm.data||{}, pre=isObj(d.pre)?d.pre:{}, ans=isObj(d.answers)?d.answers:{}; return Object.keys(pre).some(k=>pre[k]==='inspection'&&!hasAnswer(k,k==='tenanted'?d.tenanted:ans[k])); };
const NEED_ANSWER='Please answer each question Tim noted at the inspection';
const AGENT_ONLY=SHARED_TABLES.concat(['property_events','campaign_stats','buyer_feedback','property_offers','offer_links','offer_events','offer_settings','offer_clauses','offer_hits','offer_blanks','offer_blank_maps','offer_blank_reads','offer_terms','offer_term_changes','offer_drafts','offer_draft_approvals','offer_lawyer_lookups','offer_file_hashes','offer_signings','offer_signers','offer_sign_taps','offer_sign_receipts','offer_sign_marks','offer_sign_reviews','offer_sign_asks','offer_rounds','offer_documents','offer_agreements','offer_mail_drafts','offer_mail_log','offer_holds','offer_requests','offer_deposit_holders','offer_sign_undos','offer_sign_redraws','offer_confirm_holds','offer_sign_taps_live','offer_sign_marks_live','offer_sign_reviews_live']);
function mkNotices(ag){ if((ag.answers||{}).prior!=='yes') return; (DB.prior_agency_notices||=[]); (ag.answers.priorAgencies||[]).forEach((x,i)=>{ if(x.agency&&!DB.prior_agency_notices.some(n=>n.agreement_id===ag.id&&n.idx===i)) DB.prior_agency_notices.push({id:uid(),agreement_id:ag.id,idx:i,agency:x.agency,agent_name:x.agent||null,email:x.email||null,kind:x.kind,dated:x.dated||null,status:'to_send',created_at:now()}); }); }
const ok=d=>Promise.resolve({data:d,error:null}); const bad=m=>Promise.resolve({data:null,error:{message:m}});
// 029 guard_signature_identity (Tim, 26 November 2026): in person, Tim's photo ID check is in the snapshot (type, never a number, at now);
// by the signer's own link, nobody else on the agreement has the same email
const PHOTO_IDS=['nz_driver_licence','passport','nz_firearms_licence','kiwi_access_card','other_photo_id'];
function idCheckErr(snap,name,personId){ const c=(snap||{}).id_check; const photo=!!c&&PHOTO_IDS.includes(c.type)&&c.checked===true&&!('warned' in c), none=!!c&&c.type==='none'&&c.warned===true&&c.note==='Signed in person without an identity check'&&!('checked' in c)&&!('aml_file_id' in c);
  if(!c||typeof c!=='object'||!String(c.by||'').trim()||!(photo||none)) return `Choose the photo ID you checked for ${name}, and tick that you checked it and watched them sign (or confirm finishing without an ID check)`;
  if(Object.keys(c).some(k=>!['type','checked','by','at','aml_file_id','warned','note'].includes(k))) return 'Only the ID type is kept here, never its number';
  if(!(Math.abs(Date.parse(c.at)-Date.now())<=9e5)) return 'Please record the ID check again, at the time you check it';
  if(c.aml_file_id&&!(DB.aml_files||[]).some(f=>f.id===c.aml_file_id&&f.person_id===personId)) return "That AML file isn't this person's"; return null; }
function ownEmailErr(agreementId,person){ const em=String((person||{}).email||'').trim().toLowerCase(); if(!em||(DB.agreement_people||[]).some(x=>x.agreement_id===agreementId&&x.id!==person.id&&String(x.email||'').trim().toLowerCase()===em)) return 'Each person signs from their own email. Ask Tim to give each person their own email, or sign in person with him'; return null; }
// ── 058: removals and the Healthy Homes start (mirrors migrations/058_removals_hh_start.sql) ──
// record_shelf says where a record sits (an archived appraisal; an appraisal or a property file in Removed). Only these functions write
// it. A removed property file is hidden from Tim's own reads of properties (the restrictive policy) and its address is released.
const SHELF=()=>(DB.record_shelf||=[]), SHELF_RPCS=['agent_appraisal_shelve','agent_appraisal_purge','agent_property_removable','agent_property_remove','agent_property_shelve','agent_form_start'];
function propRemoved(id){ return (DB.record_shelf||[]).some(s=>s.kind==='property'&&s.record_id===id&&s.state==='removed'); }   // a declaration: the backfill as the mock loads reaches it through syncAgreement
const shelfOld=s=>Date.parse(s.at)<Date.now()-30*864e5;
function apDeleteBlock(id){ const r=(DB.appraisal_views||[]).find(v=>v.id===id); if(!r) return 'Appraisal not found';
  if(r.status==='sent'||(DB.appraisal_snapshots||[]).some(s=>s.appraisal_id===id||s.chain_id===id)) return "This appraisal has been sent, so it can't be deleted. Archive it instead: their link and sealed copy stay as they are";
  if((DB.appraisal_versions||[]).some(v=>v.appraisal_id===id||v.previous_id===id||v.chain_id===id)) return "This is an update of an appraisal already sent, so it can't be deleted. Archive it instead";
  if(['appraisal_events','appraisal_priorities','appraisal_vendor_plans','appraisal_doc_opens'].some(t=>(DB[t]||[]).some(x=>x.chain_id===id))) return "A vendor has answered or opened something on this appraisal, so it can't be deleted. Archive it instead";
  if((DB.prelistings||[]).some(l=>l.appraisal_id===id)) return "Questions before we meet were started from this appraisal, so it can't be deleted. Archive it instead";
  return ''; }
// 096 (mirrors migrations/096_remove_file.sql): the day a thing was sent; why a document keeps its file ('' when it is Tim's own and
// nobody else has seen it); what goes with a file, and seen, a mark of exactly which records that was
const shelfDay=t=>new Date(t).toLocaleDateString('en-NZ',Object.assign({day:'numeric',month:'long',timeZone:'Pacific/Auckland'},new Date(t).getFullYear()===new Date().getFullYear()?{}:{year:'numeric'}));
const isAg=e=>AGENTS.some(x=>x.toLowerCase()===String(e||'').trim().toLowerCase());
function propDocBlock(d){ const nm=d.kind==='Photo'?'A photo':'"'+String((d.title||'').trim()||(d.kind||'').trim()||d.name||'').slice(0,80)+'"', ev=(DB.property_document_events||[]).filter(e=>e.document_id===d.id);
  if(d.source==='generated') return nm+' came from a signing';
  if(d.shared_at||ev.some(e=>e.kind==='shared')) return nm+' has been shared with the owner';
  if(['Agency agreement','Variation','Notice','Vendor Declaration','Healthy Homes checklist and statement','Offer','Identity document','AML record','REINZ agreement blank','Sale and purchase agreement','Tenancy agreement','Property management agreement'].includes(d.kind)
    ||/(agreement|contract|signed|signature|identity|passport|licen[cs]e|power of attorney|statutory declaration|vendor declaration|authority to list|listing authority|appraisal given|\baml\b|\bcdd\b|\bs ?& ?p\b|s and p\b|\bdeed\b|(?<!cross[ -])\blease\b)/.test([d.kind,d.title,d.name].filter(Boolean).join(' ').toLowerCase().replace(/_/g,' '))) return nm+' is a formal paper';
  const add=ev.filter(e=>e.kind==='added'); if(!isAg(d.created_by)||!add.length||!add.every(e=>isAg(e.actor))) return "It can't be told who filed "+(d.kind==='Photo'?'a photo':nm);
  if((DB.property_forms||[]).some(f=>f.document_id===d.id)||(DB.offer_blanks||[]).some(x=>x.document_id===d.id)||(DB.appraisal_reports||[]).some(r=>r.document_id===d.id&&(DB.appraisal_views||[]).some(v=>v.id===r.appraisal_id&&v.status==='sent'))
    ||(DB.ql_listings||[]).some(q=>(q.photo_doc_ids||[]).includes(d.id))||(DB.property_document_events||[]).some(e=>e.property_id===d.property_id&&e.kind==='exported'&&e.at>=(d.created_at||''))) return nm+' has been used or sent';
  return ''; }
function propGoesWith(id){ const o=[],ids=[], rows=(t,f)=>(DB[t]||[]).filter(x=>x.property_id===id&&(!f||f(x))), add=(key,list,one,many,extra)=>{ ids.push(key+list.map(x=>x.id+(x.archived_at||'')).sort().join(',')); const n=list.filter(x=>!(['documents','photos'].includes(key)&&x.archived_at)).length; if(n) o.push(Object.assign({key,n,text:n+' '+(n===1?one:many)},extra?extra(list.filter(x=>!x.archived_at),n):{})); };
  add('visits',rows('first_visits'),'First visit','First visits'); add('rooms',rows('property_rooms',r=>!r.archived_at&&!r.first_visit_id),'room','rooms');
  add('appraisals',rows('appraisal_views',v=>v.status!=='sent'&&!SHELF().some(s=>s.kind==='appraisal'&&s.record_id===v.id&&s.state==='removed')),'draft appraisal','draft appraisals');
  add('agreements',rows('agreements'),'draft agreement','draft agreements'); add('appointments',rows('prelistings'),'appointment','appointments'); add('checks',rows('property_inspections'),'disclosures check','disclosures checks');
  add('buyers',rows('buyer_plans').filter(()=>dblHolds(id,'buyers')).map(b=>({id:b.version+rows('buyer_profiles').map(x=>x.id+(x.removed_at||'')).sort().join(',')})),'buyer plan','buyer plans');   // 085
  add('steps',(DB.timeline_steps||[]).filter(s=>(DB.property_timelines||[]).some(t=>t.id===s.timeline_id&&t.property_id===id)),'timeline step','timeline steps');
  add('package',(DB.property_timelines||[]).filter(t=>t.property_id===id&&t.campaign_package).slice(0,1).map(t=>({id:JSON.stringify(t.campaign_package)})),'marketing package','marketing packages');   // 098
  add('documents',rows('property_documents',d=>d.kind!=='Photo'),'document you filed','documents you filed',(l,n)=>({short:n+(n===1?' document':' documents'),names:l.map(d=>(d.title||'').trim()||(d.kind||'').trim()||d.name)}));
  add('photos',rows('property_documents',d=>d.kind==='Photo'),'photo','photos');
  add('people',rows('property_people',y=>y.role!=='former'),'person named on it','people named on it',(l,n)=>({short:n+(n===1?' person':' people'),names:l.map(y=>((y.legal_name||'').trim()||(y.pref_name||'').trim()||'No name')+((y.email||'').trim()?' ('+y.email.trim()+')':''))}));
  const goals=(DB.leads||[]).filter(l=>l.property_id===id), P=PT().find(x=>x.id===id)||{}, full=v=>!!v&&Object.keys(v).length>0, facts=rows('property_fact_values');
  add('answers',rows('qa_answers'),'answer you filled in','answers you filled in',(l,n)=>({short:n+(n===1?' answer':' answers')}));
  if(facts.length||[P.description,P.found,P.disclosures,P.ownership].some(full)||[P.title_ref,P.legal_description,P.owners_on_title].some(v=>String(v||'').trim())) o.push({key:'facts',n:1,text:'What is recorded about the home',short:'facts about the home'});
  ids.push(JSON.stringify([rows('property_people').map(y=>[y.id,y.role,y.legal_name,y.pref_name,y.email,y.phone]),facts.map(x=>x.id),P.description,P.found,P.disclosures,P.title_ref,goals.map(l=>l.id+l.status)]));
  return {goes:o,touches:new Set((DB.crm_communication_links||[]).filter(x=>x.property_id===id||goals.some(l=>l.id===x.lead_id)).map(x=>x.communication_id)).size,goals:goals.filter(l=>l.status==='open').length,reports:rows('area_reports',r=>['ready','sent'].includes(r.status)).length,seen:'m'+ids.join('|')}; }
function propRemoveBlock(id){ const p=PT().find(x=>x.id===id); if(!p) return 'Property not found'; const has=(t,f)=>(DB[t]||[]).some(x=>x.property_id===id&&(!f||f(x))), so=", so this file can't be removed", first=(t,k)=>{ const l=(DB[t]||[]).filter(x=>x.property_id===id&&x[k]).map(x=>x[k]).sort(); return l.length?' on '+shelfDay(l[0]):''; };
  if(['signed','live','under_offer','sold','settled','withdrawn'].includes(p.stage)) return "This file has been through signing, so it can't be removed";
  if((DB.agreements||[]).some(g=>g.property_id===id&&((g.status||'draft')!=='draft'||g.sent_at||g.signed_at||g.countersigned_at||(DB.agreement_people||[]).some(x=>x.agreement_id===g.id&&(x.signed_at||x.id_verified_at||x.user_id))||['signatures','aml_files','lawyer_links','email_log'].some(t=>(DB[t]||[]).some(x=>x.agreement_id===g.id))))) return first('agreements','sent_at')?'An agreement was sent for this file'+first('agreements','sent_at')+so:'An agreement on this file has been sent, signed or had an ID check'+so;
  if(has('prelistings',l=>(l.status||'appraisal')!=='appraisal'||l.invited_at||l.proceeded_at||l.submitted_at||l.user_id)) return 'Questions before we meet were sent for this file'+first('prelistings','invited_at')+so;
  if(has('property_people',x=>x.user_id)) return "A client's sign-in is linked to this file"+so;
  if(has('appraisal_snapshots')||has('appraisal_views',v=>v.status==='sent')) return 'An appraisal was sent to the owner'+first('appraisal_snapshots','sent_at')+so;
  if(['property_offers','offer_requests','offer_links','offer_drafts','offer_blanks','offer_documents','offer_signings','offer_agreements','offer_rounds','offer_holds','offer_confirm_holds','offer_events','offer_mail_drafts','offer_mail_log','offer_deposit_holders'].some(t=>has(t))) return 'This file has an offer, or its offer form has been set up'+so;
  if(has('property_forms')) return 'A document after signing is on this file'+so;
  const dw=(DB.property_documents||[]).filter(d=>d.property_id===id).map(propDocBlock).find(Boolean); if(dw) return dw+so;   // 096
  if(has('property_inspections',i=>i.sent_at)) return 'A disclosures check went to the owners'+first('property_inspections','sent_at')+so;
  if((DB.timeline_comments||[]).some(c=>(DB.property_timelines||[]).some(t=>t.id===c.timeline_id&&t.property_id===id))) return "The owner has written on this file's timeline"+so;
  if(has('qa_answers',q=>q.by_vendor)||has('appraisal_priorities')) return 'The owner has answered questions on this file'+so;
  if(has('appraisal_doc_opens')||has('appraisal_events')||has('appraisal_vendor_plans')) return 'The owner has opened an appraisal on this file'+so;
  const evs=(DB.property_events||[]).filter(e=>e.property_id===id&&!(e.kind==='filed_as_different'||(e.kind==='timeline_stage'&&!e.agreement_id&&isAg(e.actor))));
  if(evs.length){ const l=evs.filter(e=>e.kind!=='timeline_stage'&&e.at).map(e=>e.at).sort(); return 'This file has a recorded history'+(l.length?' from '+shelfDay(l[l.length-1]):'')+so; }
  if(has('ql_listings')||has('campaign_stats')||has('buyer_feedback')) return 'Marketing has started for this file'+so;
  return ''; }
function shelfRpc(name,a,me){
  if(!me||!AGENTS.includes(me.email)) return bad('Agent only');
  const row=(k,id)=>SHELF().find(s=>s.kind===k&&s.record_id===id)||null, drop=(k,id)=>{ DB.record_shelf=SHELF().filter(s=>!(s.kind===k&&s.record_id===id)); };
  const lblA=v=>{ const t=(v.title||'').trim(); return ((v.address||'').trim()||(/^market appraisal$/i.test(t)?'':t)||'No address yet').slice(0,400); };   // appraisal_shelf_label
  if(name==='agent_appraisal_shelve'){ if(!['archive','unarchive','remove','restore'].includes(a.p_action)) return bad('Unknown action');
    const r=(DB.appraisal_views||[]).find(v=>v.id===a.p_id); if(!r) return bad('Appraisal not found'); const s=row('appraisal',a.p_id);
    if(a.p_action==='archive'){ if(s&&s.state==='removed') return bad('This appraisal is in Removed. Bring it back first'); if(!s) SHELF().push({kind:'appraisal',record_id:a.p_id,state:'archived',at:now(),by:me.email,label:lblA(r),kept:{}}); }
    else if(a.p_action==='unarchive'){ if(s&&s.state==='removed') return bad('This appraisal is in Removed. Bring it back first'); if(s&&s.state==='archived') drop('appraisal',a.p_id); }
    else if(a.p_action==='remove'){ if(!s||s.state!=='removed'){ const why=apDeleteBlock(a.p_id); if(why) return bad(why); const was=!!s&&s.state==='archived'; drop('appraisal',a.p_id); SHELF().push({kind:'appraisal',record_id:a.p_id,state:'removed',at:now(),by:me.email,label:lblA(r),kept:{archived:was}}); } }
    else { if(!s||s.state!=='removed') return bad("This appraisal isn't in Removed"); if((s.kept||{}).with_property&&propRemoved(s.kept.with_property)) return bad('This came off with its property file. Bring the file back from Properties, under Removed');
      if(shelfOld(s)) return bad('It has been more than 30 days, so this can no longer be brought back'); if((s.kept||{}).archived) Object.assign(s,{state:'archived',at:now(),by:me.email,kept:{}}); else drop('appraisal',a.p_id); }
    save(); const n=row('appraisal',a.p_id); return ok({id:a.p_id,state:n?n.state:null}); }
  if(name==='agent_appraisal_purge'){ const s=row('appraisal',a.p_id); if(!s||s.state!=='removed') return bad("This appraisal isn't in Removed"); if(!shelfOld(s)) return bad('A removed appraisal is kept for 30 days first');
    if((s.kept||{}).held) return ok({purged:false,ready:false,why:s.kept.held});
    if((DB.appraisal_views||[]).some(v=>v.id===a.p_id)){ const why=apDeleteBlock(a.p_id); if(why){ s.kept=Object.assign({},s.kept,{held:why}); save(); return ok({purged:false,ready:false,why}); }
      if(a.p_dry) return ok({purged:false,ready:true});
      DB.appraisal_views=DB.appraisal_views.filter(v=>v.id!==a.p_id); ['appraisal_comps','appraisal_media','appraisal_assets','appraisal_drafts','appraisal_reports','appraisal_buyer_checks'].forEach(t=>{ if(DB[t]) DB[t]=DB[t].filter(x=>x.appraisal_id!==a.p_id); }); }
    else if(a.p_dry) return ok({purged:false,ready:true});
    drop('appraisal',a.p_id); save(); return ok({purged:true,ready:false}); }
  if(name==='agent_property_removable'){ if(propRemoved(a.p_id)) return ok({ok:false,removed:true,why:'This file is in Removed'}); const why=propRemoveBlock(a.p_id); return ok(Object.assign({ok:why==='',removed:false,why},why?{}:propGoesWith(a.p_id))); }
  if(name==='agent_property_remove'){ if(!PT().some(x=>x.id===a.p_id)) return bad('Property not found'); if(propRemoved(a.p_id)) return ok({id:a.p_id,state:'removed'}); const why=propRemoveBlock(a.p_id), w=Object.assign({ok:why==='',removed:false,why},why?{}:propGoesWith(a.p_id)); if(!w.ok||w.seen!==a.p_seen) return ok({id:a.p_id,state:'changed',now:w}); return shelfRpc('agent_property_shelve',{p_id:a.p_id,p_action:'remove'},me); }   // 096
  if(name==='agent_property_shelve'){ if(!['remove','restore'].includes(a.p_action)) return bad('Unknown action'); const p=PT().find(x=>x.id===a.p_id); if(!p) return bad('Property not found'); const s=row('property',a.p_id);
    if(a.p_action==='remove'){ if(s) return ok({id:a.p_id,state:'removed',appraisals:0}); const why=propRemoveBlock(a.p_id); if(why) return bad(why); if(p.profile_only) return bad("This is a lead's property, not a property file, so it isn't removed here"); const went=propGoesWith(a.p_id).goes; let n=0;   // 059 record_shelf_profile_only; 096 went
      (DB.appraisal_views||[]).filter(v=>v.property_id===a.p_id).forEach(v=>{ const x=row('appraisal',v.id); if(x&&x.state==='removed') return; const was=!!x&&x.state==='archived'; drop('appraisal',v.id); SHELF().push({kind:'appraisal',record_id:v.id,state:'removed',at:now(),by:me.email,label:lblA(v),kept:{with_property:a.p_id,archived:was}}); n++; });
      SHELF().push({kind:'property',record_id:a.p_id,state:'removed',at:now(),by:me.email,label:((p.address||'').trim()||'No address yet').slice(0,400),kept:{address:p.address||'',went}}); p.address=''; p.updated_at=now(); save(); return ok({id:a.p_id,state:'removed',appraisals:n}); }
    if(!s) return bad("This file isn't in Removed"); if((s.kept||{}).joined_to) return bad('This file was joined to '+((PT().find(x=>x.id===s.kept.joined_to)||{}).address||'another one')+', so it stays in Removed'); if(shelfOld(s)) return bad('It has been more than 30 days, so this file can no longer be brought back here');
    const addr=(s.kept||{}).address||'', nm=x=>String(x||'').replace(/\s+/g,' ').trim().toLowerCase();
    if(addr.trim().length>=3&&PT().some(o=>o.id!==a.p_id&&nm(o.address)===nm(addr))) return bad('Another property file now has this address ('+addr.trim()+'). Use that file, or remove it first');
    drop('property',a.p_id); p.address=addr; let n=0; const back=[];
    SHELF().filter(x=>x.kind==='appraisal'&&x.state==='removed'&&(x.kept||{}).with_property===a.p_id).forEach(x=>{ if(x.kept.archived) Object.assign(x,{state:'archived',at:now(),by:me.email,kept:{}}); else { back.push(x); n++; } });
    DB.record_shelf=SHELF().filter(x=>!back.includes(x)); save(); return ok({id:a.p_id,state:null,appraisals:n}); }
  if(name==='agent_form_start'){ if(a.p_kind!=='healthy_homes') return bad('Only the Healthy Homes checklist is started here'); if(propRemoved(a.p_property)) return bad('This file is in Removed');
    const g=(DB.agreements||[]).filter(x=>x.property_id===a.p_property&&!['ended','cancelled'].includes(x.status)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?1:-1)[0]; if(!g||!['signed','countersigned'].includes(g.status)) return bad('This comes after the agreement is signed');
    const F=(DB.property_forms||=[]); let fm=F.find(x=>x.agreement_id===g.id&&x.kind===a.p_kind);
    if(!fm){ fm={id:uid(),property_id:g.property_id,agreement_id:g.id,kind:a.p_kind,form_version:'HH-2026-11',status:'draft',data:{},agent_data:{},created_by:me.email,created_at:now(),updated_at:now(),document_id:null}; F.push(fm); (DB.agreement_events||=[]).push({id:uid(),agreement_id:g.id,at:now(),actor:me.email,kind:'form_started',detail:{form:a.p_kind,by:'agent'}}); save(); }
    return ok(fm.id); }
  return bad('unknown rpc '+name); }
// ── 097: the check for doubles (mirrors migrations/097_doubles.sql) ──
// doubles_told_apart: Tim reads it, only agent_double_tell writes it. Nothing joins but through the three *_double_join functions, which check
// the pair again and that nothing on either record changed since the page looked (seen). The words here are the database's own.
const DTA=()=>(DB.doubles_told_apart||=[]), DBL_RPCS=['agent_doubles','agent_double_get','agent_double_tell','agent_person_double_join','agent_home_double_join','agent_goal_double_join'];
const dblN=(n,one,many)=>n+' '+(n===1?one:many), dblRows=(t,f)=>(DB[t]||[]).filter(f), dblIsPhone=k=>k==='mobile'||k==='phone', dblSt=a=>String(a||'').split(',')[0].trim();
const dblName=id=>{ const c=CT().find(x=>x.id===id); return (c&&(String(c.display_name||'').trim()||c.legal_name||c.preferred_name))||'Name not known'; };
const dblOnGoal=(l,id)=>l.contact_id===id||LPP().some(x=>x.lead_id===l.id&&x.contact_id===id);
function dblPairs(){ const out=[], add=(kind,x,y,why)=>{ const [a,b]=[x,y].sort(); if(!DTA().some(t=>t.kind===kind&&t.a===a&&t.b===b)&&!out.some(o=>o.kind===kind&&o.a===a&&o.b===b)) out.push({kind,a,b,why}); };
  const ppl=CT().filter(c=>(c.kind||'person')==='person'&&!c.archived_at), meth=id=>CM().filter(m=>m.contact_id===id&&m.value_norm&&(m.kind==='email'||dblIsPhone(m.kind))).map(m=>(m.kind==='email'?'e:':'n:')+m.value_norm);
  const homesOf=id=>new Set(CPL().filter(x=>x.contact_id===id&&x.is_current).map(x=>x.property_id).concat(PLK().filter(x=>x.contact_id===id&&x.property_id).map(x=>x.property_id),LD().filter(l=>l.property_id&&dblOnGoal(l,id)).map(l=>l.property_id)));
  ppl.forEach((x,i)=>ppl.slice(i+1).forEach(y=>{ const sh=meth(x.id).filter(v=>meth(y.id).includes(v)), n=sh.some(v=>v[0]==='n'), e=sh.some(v=>v[0]==='e'), nm=c=>[c.display_name||c.legal_name||c.preferred_name,c.legal_name].map(norm).filter(v=>v.includes(' '));
    if(n||e) add('person',x.id,y.id,n&&e?'Same phone number and email':n?'Same phone number':'Same email'); else if(nm(x).some(v=>nm(y).includes(v))&&[...homesOf(x.id)].some(h=>homesOf(y.id).has(h))) add('person',x.id,y.id,'Same name, same home'); }));
  const homes=PT().filter(p=>String(p.address||'').trim()&&!propRemoved(p.id));
  homes.forEach((x,i)=>homes.slice(i+1).forEach(y=>{ const same=norm(x.address)===norm(y.address), m=same?'same':window.APPR?APPR.addrMatch(x.address,y.address):''; if(m!=='same'&&m!=='maybe') return;
    if((DB.property_events||[]).some(e=>e.kind==='filed_as_different'&&((e.property_id===x.id&&((e.detail||{}).like||[]).some(k=>k.id===y.id))||(e.property_id===y.id&&((e.detail||{}).like||[]).some(k=>k.id===x.id))))) return;
    add('home',x.id,y.id,m==='maybe'?'Same street and number, one with no suburb':same?'Same address':'Same address, written two ways'); }));
  const open=LD().filter(l=>l.status==='open'&&l.contact_id);
  open.forEach((x,i)=>open.slice(i+1).forEach(y=>{ if(x.kind===y.kind&&x.contact_id===y.contact_id&&(x.property_id||null)===(y.property_id||null)&&(x.kind==='seller'||norm(x.place)===norm(y.place))) add('goal',x.id,y.id,x.kind==='seller'?'Same person, same home':'Same person, both looking to buy'); }));
  return out; }
const dblPlace=l=>String((PT().find(p=>p.id===l.property_id)||{}).address||'').trim()||String(l.place||'').trim();
const dblNames=(k,a,b)=>{ if(k==='person') return {a_name:dblName(a),b_name:dblName(b)}; if(k==='home') return {a_name:String(PT().find(p=>p.id===a).address).trim(),b_name:String(PT().find(p=>p.id===b).address).trim()}; const x=LD().find(l=>l.id===a),y=LD().find(l=>l.id===b); return {a_name:dblName(x.contact_id),b_name:dblName(y.contact_id),goal:x.kind,place:dblPlace(x)}; };
const dblLive=(k,id)=>k==='person'?CT().some(c=>c.id===id&&!c.archived_at):k==='home'?PT().some(p=>p.id===id)&&!propRemoved(id):LD().some(l=>l.id===id&&l.status==='open');
function dblFormal(k,id){ if(k==='goal') return ''; if(k==='home') return propRemoveBlock(id).replace(/, so (this file|it) can't be removed$/,''); const c=CT().find(x=>x.id===id)||{}, linked=src=>PLK().filter(l=>l.contact_id===id&&l.source===src).map(l=>l.source_id);
  if(PP().some(x=>x.user_id&&(x.contact_id===id||linked('property_people').includes(x.id)))||dblRows('prelistings',x=>x.user_id&&linked('prelisting').includes(x.id)).length||dblRows('agreement_people',x=>x.user_id&&(x.contact_id===id||linked('agreement_people').includes(x.id))).length||dblRows('appraisal_priorities',x=>x.contact_id===id).length) return 'has a sign-in';
  if((c.aml_status||'none')!=='none'||dblRows('aml_files',x=>x.contact_id===id).length) return 'has had an ID check';
  if(dblRows('agreement_people',x=>x.contact_id===id||linked('agreement_people').includes(x.id)).some(x=>{ const g=(DB.agreements||[]).find(y=>y.id===x.agreement_id)||{}; return x.signed_at||x.id_verified_at||(g.status||'draft')!=='draft'||g.sent_at; })) return 'is on an agreement that was sent or signed';
  return linked('offer_signer').length?'is on an offer that was sent or signed':''; }
const dblTouches=f=>new Set(CCL().filter(f).map(x=>x.communication_id)).size;
function dblWant(w){ const nb=(w.criteria||{}).note||w.notes, m0=v=>'$'+Number(v).toLocaleString('en-NZ'); return [w.motivation&&'motivation '+w.motivation,w.timeframe&&'timeframe '+w.timeframe,w.price_expectation!=null&&'price hopes '+m0(w.price_expectation),w.price_min!=null&&'price from '+m0(w.price_min),w.price_max!=null&&'price to '+m0(w.price_max),(w.suburbs||[]).length&&'areas '+w.suburbs.join(', '),w.bedrooms_min!=null&&'bedrooms at least '+w.bedrooms_min,nb&&'note '+nb].filter(Boolean).join('; '); }
function dblSide(k,id){ const o=[]; let w=0; const say=(n,one,many,by)=>{ if(n>0) o.push(dblN(n,one,many)); w+=n*(by||1); }, f=dblFormal(k,id);
  if(k==='person'){ const c=CT().find(x=>x.id===id), ms=CM().filter(m=>m.contact_id===id).sort((x,y)=>(y.is_primary?1:0)-(x.is_primary?1:0)), ph=ms.filter(m=>dblIsPhone(m.kind)), em=ms.filter(m=>m.kind==='email'), v=m=>m.value+(m.opted_out_at?' (opted out)':'');
    o.push(...(ph.length?ph.map(v):['No phone number']),...(em.length?em.map(v):['No email'])); w+=ph.length+em.length;
    const own=[...new Set(CPL().filter(x=>x.contact_id===id&&x.is_current&&['owner','vendor'].includes(x.role)).map(x=>x.property_id))].map(p=>PT().find(q=>q.id===p)).filter(q=>q&&q.address); if(own.length) o.push(own.length===1?'Owns '+dblSt(own[0].address):'Owns '+own.length+' homes'); w+=own.length;
    const on=[...new Set(PP().filter(x=>x.contact_id===id&&x.role!=='former'&&!propRemoved(x.property_id)).map(x=>x.property_id))]; if(on.length) o.push(on.length===1?'On the file for '+(dblSt((PT().find(q=>q.id===on[0])||{}).address)||'a home with no address yet'):'On '+on.length+' property files'); w+=on.length*2;
    const lw=PLK().filter(x=>x.contact_id===id&&x.source==='lawyer_link').length; if(lw) o.push('Lawyer on '+dblN(lw,'file','files')); w+=lw;
    const g=LD().filter(l=>dblOnGoal(l,id)), op=g.filter(l=>l.status==='open').length; say(op,'open goal','open goals',2); say(g.length-op,'closed goal','closed goals',2);
    say(dblTouches(x=>x.contact_id===id),'call or visit','calls and visits'); if(String(c.notes||'').trim()){ o.push('1 note'); w++; } say(dblRows('property_documents',x=>x.contact_id===id&&!x.archived_at).length,'photo or document','photos and documents');
    if(dblRows('report_signups',x=>x.contact_id===id).length){ o.push('Signed up on the sales report'); w++; } say(dblRows('area_reports',x=>x.contact_id===id).length,'area report','area reports'); if(c.marketing_consent==='opted_out') o.push('No emails from you'); if(c.status==='do_not_contact') o.push('Do not contact'); if(c.status==='deceased') o.push('Has died');
    if(f){ o.push(f[0].toUpperCase()+f.slice(1)); w+=5; } return {id,name:dblName(id),lines:o,weight:w,formal:f}; }
  if(k==='home'){ const p=PT().find(x=>x.id===id), docs=dblRows('property_documents',d=>d.property_id===id&&!d.archived_at), ph=docs.filter(d=>d.kind==='Photo').length, of=t=>dblRows(t,x=>x.property_id===id);
    if(p.profile_only) o.push('From a goal, not a property file yet'); else w+=2; o.push(ph?dblN(ph,'photo','photos'):'No photos'); w+=ph; say(docs.length-ph,'document','documents'); say(of('property_people').filter(x=>x.role!=='former').length,'person','people');
    const g=of('leads'), op=g.filter(l=>l.status==='open').length; say(op,'open goal','open goals',2); say(g.length-op,'closed goal','closed goals',2); say(of('first_visits').length,'First visit','First visits',3);
    say(of('appraisal_views').filter(v=>v.status!=='sent').length,'draft appraisal','draft appraisals',2); say(of('agreements').filter(v=>(v.status||'draft')==='draft'&&!v.sent_at).length,'draft agreement','draft agreements',2); if(dblHolds(id,'buyers')){ o.push('Buyer plan'); w+=2; } if(cpPkgThere(id)){ o.push('Marketing package'); w+=2; } say(of('area_reports').length,'area report','area reports'); say(dblTouches(x=>x.property_id===id),'call or visit','calls and visits');
    if(f){ o.push(f); w+=20; } return {id,name:String(p.address).trim(),lines:o,weight:w,formal:f,file:!p.profile_only}; }
  const l=LD().find(x=>x.id===id), st=CTK().find(x=>x.lead_id===id&&!x.done_at); o.push('Started '+shelfDay(l.created_at)); if(String(l.came_from||'').trim()) o.push(l.came_from.slice(0,80)); if(st){ o.push('Next step: '+st.title+(st.due_at?', '+shelfDay(st.due_at):'')); w+=2; } else o.push('No next step');
  say(LPP().filter(x=>x.lead_id===id).length,'person','people'); say(dblTouches(x=>x.lead_id===id),'call or visit','calls and visits'); say(CTK().filter(x=>x.lead_id===id&&x.done_at).length,'step done','steps done'); say(dblRows('property_notes',x=>x.lead_id===id&&!x.removed_at).length+(String(l.notes||'').trim()?1:0),'note','notes');
  say(dblRows('area_reports',x=>x.lead_id===id).length,'area report','area reports'); if(PRF2().some(x=>x.lead_id===id&&dblWant(x))){ o.push('What they want is filled in'); w+=2; } if(l.lockedon_added_at){ o.push('Added to LockedOn'); w++; }
  return {id,name:dblName(l.contact_id),goal:l.kind,place:dblPlace(l),lines:o,weight:w,formal:''}; }
const dblTwins=(keep,g,live)=>PP().filter(k=>k.property_id===keep&&(!live||k.role!=='former')&&((g.contact_id&&k.contact_id===g.contact_id)||(g.email&&norm(k.email)===norm(g.email))||(g.legal_name&&norm(k.legal_name)===norm(g.legal_name)&&(!g.email||!k.email))||(k.role==='former'&&[g.legal_name,g.pref_name].some(n=>n&&[norm(k.legal_name),norm(k.pref_name)].includes(norm(n))))));
const dblThere=(keep,g,live)=>dblTwins(keep,g,live).length>0;
const dblApOff=(keep,go)=>{ const on=(e,f)=>PP().some(k=>k.property_id===keep&&(k.role==='former')===f&&k.email&&norm(k.email)===norm(e)), nm=l=>PP().some(k=>k.property_id===keep&&k.role==='former'&&norm(l.contact_name)&&[norm(k.legal_name),norm(k.pref_name)].includes(norm(l.contact_name))); return [...new Set(dblRows('prelistings',l=>l.property_id===go&&l.contact_email&&(on(l.contact_email,true)||nm(l))&&!on(l.contact_email,false)).map(l=>String(l.contact_name||'').trim()||l.contact_email))].sort().join(' and '); };
const bdThere=id=>(DB.buyer_plans||[]).some(b=>b.property_id===id&&(['summary','headline','ad_line','vision','private_note'].some(f=>String(b[f]||'').trim())||['shots','tips','targets','spaces'].some(f=>(b[f]||[]).length)))||(DB.buyer_profiles||[]).some(b=>b.property_id===id&&!b.removed_at);   // 096 buyer_plan_there
const dblHolds=(id,w)=>w==='buyers'?bdThere(id):({visit:['first_visits','property_rooms'],agreement:['agreements'],appointment:['prelistings'],check:['property_inspections']})[w].some(t=>(DB[t]||[]).some(x=>x.property_id===id));
function dblDiffer(go,keep){ const G=CT().find(x=>x.id===go)||{},K=CT().find(x=>x.id===keep)||{}; return [['display_name','saved as'],['legal_name','legal name'],['first_name','first name'],['last_name','last name'],['preferred_name','goes by'],['organisation_name','firm']].filter(([f])=>norm(G[f])&&norm(K[f])&&norm(G[f])!==norm(K[f])&&!(f!=='organisation_name'&&(' '+norm(K[f])+' ').includes(' '+norm(G[f])+' '))).map(([f,t])=>t+' '+String(G[f]).trim()).join('; '); }
const cpPkgThere=id=>(DB.property_timelines||[]).some(t=>t.property_id===id&&t.campaign_package);   // 098 campaign_package_there
function dblPlan(k,keep,go){ const m=[],s=[]; let e=[],no=''; const say=(n,one,many)=>{ if(n>0) m.push(dblN(n,one,many)); }, f=dblFormal(k,go);
  if(k==='person'){ const kn=dblName(keep),G=CT().find(x=>x.id===go),K=CT().find(x=>x.id===keep); if(f) no='The other record '+f+', so that one must be kept'; if(String(G.notes||'').trim()) m.push('the note');
    const nw=CM().filter(q=>q.contact_id===go&&!CM().some(z=>z.contact_id===keep&&z.value_norm===q.value_norm)); say(nw.filter(q=>dblIsPhone(q.kind)).length,'number','numbers'); say(nw.filter(q=>q.kind==='email').length,'email','emails'); say(LD().filter(l=>dblOnGoal(l,go)).length,'goal','goals'); say(dblTouches(x=>x.contact_id===go),'call or visit','calls and visits');
    say(CTK().filter(x=>x.contact_id===go&&!x.lead_id&&!x.done_at).length,'next step','next steps'); if(PRF2().some(x=>x.contact_id===go&&!x.lead_id&&dblWant(x))) m.push('what they want'); say(dblRows('property_documents',x=>x.contact_id===go).length,'photo or document','photos and documents');
    say(new Set(CPL().filter(x=>x.contact_id===go&&x.is_current).map(x=>x.property_id)).size,'home they are linked to','homes they are linked to'); say(CRR().filter(r=>(r.from_contact_id===go&&r.to_contact_id!==keep)||(r.to_contact_id===go&&r.from_contact_id!==keep)).length,'person around them','people around them'); say(dblRows('area_reports',x=>x.contact_id===go).length,'area report','area reports'); if(dblRows('report_signups',x=>x.contact_id===go).length) m.push('the sales report sign-up');
    const d=dblDiffer(go,keep); if(d) s.push('Where the two differ, '+kn+' keeps what is there and the other goes in the notes: '+d+'.'); if([G,K].some(c=>c.marketing_consent==='opted_out')) s.push('One of them said no to emails from you, so that stays a no.'); if([G,K].some(c=>c.status==='deceased')) s.push('Stays marked as having died.'); else if([G,K].some(c=>c.status==='do_not_contact')) s.push('Stays marked do not contact.');
    PP().filter(x=>x.contact_id===go&&x.role!=='former'&&PP().some(y=>y.property_id===x.property_id&&y.contact_id===keep&&y.role!=='former')).forEach(x=>s.push('Both are on the file for '+(dblSt((PT().find(q=>q.id===x.property_id)||{}).address)||'a home with no address yet')+', so it lists the same person twice until you take one off there.'));
    e=[...new Set(CM().filter(q=>[keep,go].includes(q.contact_id)&&q.kind==='email'&&q.got!=='found').map(q=>q.value_norm))].sort(); }
  else if(k==='home'){ const K=PT().find(x=>x.id===keep),G=PT().find(x=>x.id===go), of=t=>dblRows(t,x=>x.property_id===go), formal=propRemoveBlock(keep)!==''; if(f) no=f+' (the other one), so that one must be kept'; else if(K.profile_only&&!G.profile_only) no='The other one is a property file, so that one must be kept'; else [['agreement','a draft agreement'],['visit','a First visit or rooms'],['check','a disclosures check'],['buyers','a buyer plan']].forEach(([w,t])=>{ if(!no&&dblHolds(go,w)&&!dblHolds(keep,w)) no='The other one has '+t+', so that one must be kept'; });
    const ds=of('property_documents'); say(ds.filter(d=>d.kind==='Photo').length,'photo','photos'); say(ds.filter(d=>d.kind!=='Photo').length,'document','documents'); say(of('leads').length,'goal','goals'); const pp=of('property_people').filter(x=>x.role!=='former'), nw=pp.filter(x=>!dblThere(keep,x)), twin=pp.filter(x=>dblThere(keep,x)); say(nw.length,'person','people'); if(nw.length&&formal) s.push('People come across as a contact, not an owner, because this file has something signed or sent.');
    const tw=twin.filter(x=>dblThere(keep,x,true)), off=twin.filter(x=>!dblThere(keep,x,true)), said=l=>l.map(x=>x.legal_name||x.pref_name||x.email).join(' and '), apOff=dblApOff(keep,go), em=l=>l.map(x=>norm(x)).filter(Boolean);
    if(tw.length) s.push(said(tw)+(tw.length===1?' is already on the one you keep, so is not added again.':' are already on the one you keep, so are not added again.')); if(off.length) s.push(said(off)+(off.length===1?' was taken off the one you keep, so is not added again.':' were taken off the one you keep, so are not added again.'));
    tw.forEach(x=>{ const z=dblTwins(keep,x,true), me=x.email&&!z.some(y=>y.email)?x.email.trim():'', mp=x.phone&&!z.some(y=>y.phone)?x.phone.trim():''; if(me||mp) s.push('For '+(x.legal_name||x.pref_name||'Someone on both')+', the one you keep has no '+[me&&'email',mp&&'phone number'].filter(Boolean).join(' or ')+'. The other one has '+[me,mp].filter(Boolean).join(' and ')+': add it yourself if you want it there.'); });
    const had=em(PP().filter(x=>x.property_id===keep&&x.role!=='former').map(x=>x.email).concat(dblRows('prelistings',x=>x.property_id===keep&&x.status!=='closed'&&(x.created_at||'')>=(K.cycle_at||'')).map(x=>x.contact_email))), came=em(nw.map(x=>x.email).concat(dblHolds(keep,'appointment')||apOff?[]:of('prelistings').filter(x=>x.status!=='closed'&&(x.created_at||'')>=(K.cycle_at||'')).map(x=>x.contact_email))); if(came.some(x=>!had.includes(x))) e=[...new Set(had.concat(came))].sort();
    say(dblTouches(x=>x.property_id===go),'call or visit','calls and visits'); say(CTK().filter(x=>x.property_id===go&&!x.lead_id&&!x.done_at).length,'next step','next steps'); if(PRF2().some(x=>x.property_id===go&&dblWant(x))) m.push('what they want'); say(of('qa_answers').filter(x=>!dblRows('qa_answers',y=>y.property_id===keep&&y.question_key===x.question_key&&(y.contact_id||null)===(x.contact_id||null)).length).length,'answer you filled in','answers you filled in'); { const nb=of('qa_answers').filter(x=>dblRows('qa_answers',y=>y.property_id===keep&&y.question_key===x.question_key&&(y.contact_id||null)===(x.contact_id||null)).length).length; if(nb) s.push((nb===1?"One answer is on both. The other one's stays":nb+" answers are on both. The other one's stay")+' on the file in Removed.'); } say(of('appraisal_views').length,'draft appraisal','draft appraisals'); say(of('area_reports').length,'area report','area reports');
    [['buyers','Both have a buyer plan. The other one\'s stays on the file in Removed.'],['visit','Both have a First visit or rooms. The other one\'s stay on the file in Removed.','the First visit'],['agreement','Both have an agreement started. The other one\'s draft stays on the file in Removed.','the draft agreement'],['appointment','Both have an appointment. The other one\'s stays on the file in Removed.','the appointment'],['check','Both have a disclosures check. The other one\'s stays on the file in Removed.','the disclosures check']].forEach(([w,both,one])=>{ if(!dblHolds(go,w)) return; if(dblHolds(keep,w)) s.push(both); else if(w==='appointment'&&apOff) s.push("The other one's appointment is with "+apOff+', who was taken off the one you keep, so it stays on the file in Removed.'); else if(w==='appointment') m.push(one); });
    if(!no&&cpPkgThere(go)) s.push(cpPkgThere(keep)?"Both have a marketing package. The other one's stays on the file in Removed.":'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.'); }
  else { const G=LD().find(x=>x.id===go); if(String(G.notes||'').trim()||String(G.said||'').trim()) m.push('the notes'); say(dblRows('property_notes',x=>x.lead_id===go).length,'note about the home','notes about the home'); say(dblTouches(x=>x.lead_id===go),'call or visit','calls and visits'); say(CTK().filter(x=>x.lead_id===go&&x.done_at).length,'step done','steps done');
    if(CTK().some(x=>x.lead_id===go&&!x.done_at)){ if(CTK().some(x=>x.lead_id===keep&&!x.done_at)) s.push('Both have a next step. The one you keep stays, and the other goes in the notes.'); else m.push('the next step'); } say(LPP().filter(x=>x.lead_id===go&&!LPP().some(y=>y.lead_id===keep&&y.contact_id===x.contact_id)).length,'more person','more people');
    if(PRF2().some(x=>x.lead_id===go&&dblWant(x))){ if(PRF2().some(x=>x.lead_id===keep)) s.push('Both say what they want. The one you keep stays, and the other goes in the notes.'); else m.push('what they want'); } say(dblRows('area_reports',x=>x.lead_id===go).length,'area report','area reports'); if(G.lockedon_added_at) s.push('Nothing on LockedOn changes.'); }
  return {ok:no==='',why:no,moves:m,stays:s,emails:e}; }
// the mark: every row either record is named on, as they are now
function dblMark(ids){ return JSON.stringify(Object.keys(DB).filter(t=>Array.isArray(DB[t])&&t!=='doubles_told_apart').map(t=>DB[t].filter(r=>r&&Object.values(r).some(v=>ids.includes(v)))).filter(l=>l.length)); }
function dblGet(k,p,q){ const [a,b]=[p,q].sort(), d=dblPairs().find(x=>x.kind===k&&x.a===a&&x.b===b); if(!d) return {state:'gone'}; const A=dblSide(k,a),B=dblSide(k,b), pa=dblPlan(k,a,b),pb=dblPlan(k,b,a); let stop='';
  if(A.formal&&B.formal) stop=k==='person'?"These two can't be joined, because both have something that has to stay as it is. "+A.name+' '+A.formal+', and '+(A.name===B.name?'the other record':B.name)+' '+B.formal+'.':"These two can't be joined, because both have something signed or sent. The first: "+A.formal+'. The second: '+B.formal+'.';
  else if(!pa.ok&&!pb.ok){ const lo=t=>t.charAt(0).toLowerCase()+t.slice(1); stop="These two can't be joined. To keep the first: "+lo(pa.why)+'. To keep the second: '+lo(pb.why)+'.'; }
  const h=dblMark([a,b]); let n=0; for(let i=0;i<h.length;i++) n=(n*31+h.charCodeAt(i))|0; return {state:'ready',kind:k,why:d.why,stop,a:Object.assign(A,{keep:pa}),b:Object.assign(B,{keep:pb}),seen:'d'+n+'.'+h.length}; }
// the database's trigger campaign_person_off (098): someone brought across by a join wasn't an owner here when its buyer plan began.
// Called with the part they had before: a home with something sent or shared takes an owner in as a contact
const PT_CAME=(x,home)=>(DB.property_timelines||[]).filter(t=>t.property_id===home&&!t.closed_at).forEach(t=>{ (t.campaign_owner_new||={})[x.id]={owner:now(),came:now()}; if(x.role!=='contact') t.campaign_buyers_ok_at=null; });
function dblRpc(name,a,me){ if(!me||!AGENTS.includes(me.email)) return bad('Agent only');
  if(name==='agent_doubles'){ const ord=['person','home','goal']; return ok({pairs:dblPairs().map(d=>Object.assign({},d,dblNames(d.kind,d.a,d.b))).sort((x,y)=>ord.indexOf(x.kind)-ord.indexOf(y.kind)||(x.a_name<y.a_name?-1:1)),told:DTA().filter(t=>dblLive(t.kind,t.a)&&dblLive(t.kind,t.b)).map(t=>Object.assign({kind:t.kind,a:t.a,b:t.b,at:t.told_at},dblNames(t.kind,t.a,t.b))).reverse()}); }
  if(name==='agent_double_get') return ok(dblGet(a.p_kind,a.p_a,a.p_b));
  if(name==='agent_double_tell'){ const [x,y]=[a.p_a,a.p_b].sort(); if(a.p_on){ if(!dblLive(a.p_kind,x)||!dblLive(a.p_kind,y)) return bad('One of these is gone. Go back to the list'); if(!DTA().some(t=>t.kind===a.p_kind&&t.a===x&&t.b===y)) DTA().push({kind:a.p_kind,a:x,b:y,told_at:now(),told_by:me.email}); } else DB.doubles_told_apart=DTA().filter(t=>!(t.kind===a.p_kind&&t.a===x&&t.b===y)); save(); return ok({kind:a.p_kind,a:x,b:y,on:a.p_on}); }
  const k={agent_person_double_join:'person',agent_home_double_join:'home',agent_goal_double_join:'goal'}[name], keep=a.p_keep, go=a.p_go; if(!keep||!go||keep===go) return bad('Choose the one to keep');
  const g=dblGet(k,keep,go); if(g.state==='gone') return ok(g); if(g.seen!==a.p_seen||g.stop||!(g.a.id===keep?g.a:g.b).keep.ok) return ok({state:'changed',now:g});
  const dt=new Date().toLocaleDateString('en-NZ',{day:'numeric',month:'short',year:'numeric',timeZone:'Pacific/Auckland'}), end=n=>{ save(); return ok({state:'joined',id:keep,name:n}); }, put=(t,f,from)=>(DB[t]||[]).filter(x=>x[f]===from).forEach(x=>{ x[f]=keep; });
  if(k==='person'){ const G=CT().find(x=>x.id===go),K=CT().find(x=>x.id===keep), d=dblDiffer(go,keep), moved={goals:LD().filter(l=>dblOnGoal(l,go)).map(l=>l.id)};
    CM().filter(q=>q.contact_id===go).forEach(q=>{ const t=CM().filter(z=>z.contact_id===keep&&z.value_norm===q.value_norm&&(z.kind===q.kind||(dblIsPhone(z.kind)&&dblIsPhone(q.kind)))); if(!t.some(z=>z.kind===q.kind)) CM().push(Object.assign({},q,{id:uid(),contact_id:keep,is_primary:!CM().some(z=>z.contact_id===keep&&(z.kind===q.kind||(dblIsPhone(z.kind)&&dblIsPhone(q.kind))))})); if(q.opted_out_at) t.forEach(z=>{ z.opted_out_at=z.opted_out_at||q.opted_out_at; }); });
    CM().filter(z=>z.contact_id===keep&&dblIsPhone(z.kind)&&!z.opted_out_at).forEach(z=>{ const o=CM().find(q=>[keep,go].includes(q.contact_id)&&dblIsPhone(q.kind)&&q.value_norm===z.value_norm&&q.opted_out_at); if(o) z.opted_out_at=o.opted_out_at; });
    ['first_name','last_name','preferred_name','legal_name','organisation_name','how_met'].forEach(f=>{ if(!String(K[f]||'').trim()&&G[f]) K[f]=G[f]; }); const rank=['lead','contact','customer','client']; if(rank.indexOf(ctRel(G))>rank.indexOf(ctRel(K))) K.relationship=ctRel(G); if(G.marketing_consent==='opted_out') K.marketing_consent='opted_out'; ['do_not_contact','deceased'].forEach(z=>{ if(G.status===z) K.status=z; });
    if(d) K.notes=[K.notes||'','From the record joined on '+dt+': '+d+'.'].filter(Boolean).join('\n'); const hadNotes=G.notes;
    CPL().filter(x=>x.contact_id===go).forEach(x=>{ if(!CPL().some(y=>y.contact_id===keep&&y.property_id===x.property_id&&y.role===x.role)) CPL().push(Object.assign({},x,{id:uid(),contact_id:keep})); x.is_current=false; x.ended_on=x.ended_on||now().slice(0,10); });
    PLK().filter(x=>x.contact_id===go&&!['lead','lead_person'].includes(x.source)).forEach(x=>{ x.contact_id=keep; }); PLK().filter(x=>x.doubt_contact_id===go).forEach(x=>{ if(x.contact_id===keep) Object.assign(x,{matched_by:'tim',doubt:null,doubt_contact_id:null}); else x.doubt_contact_id=keep; });
    moved.goals.forEach(id=>leadPersonJoin(id,go,keep)); if((G.custom||{}).joined_to!==keep) leadPersonJoin('none',go,keep);
    [['property_people','contact_id'],['first_visit_people','contact_id'],['qa_answers','contact_id'],['ql_listings','vendor_contact_id'],['report_signups','contact_id'],['area_reports','contact_id']].forEach(([t,f])=>put(t,f,go)); (DB.agreement_people||[]).filter(x=>x.contact_id===go&&!x.signed_at).forEach(x=>{ x.contact_id=keep; });
    Object.assign(G,{archived_at:now(),archived_by:null,status:'archived',notes:[hadNotes||'','Joined to another record by Tim on '+dt].filter(Boolean).join('\n'),custom:Object.assign({},G.custom||{},{joined_to:keep,joined:{to:keep,at:now(),by:me.email,moved}})}); return end(dblName(keep)); }
  if(k==='home'){ const G=PT().find(x=>x.id===go),K=PT().find(x=>x.id===keep), formal=propRemoveBlock(keep)!=='', holds=['visit','agreement','appointment','check'].filter(w=>dblHolds(keep,w)||(w==='appointment'&&dblApOff(keep,go))), moved={documents:dblRows('property_documents',d=>d.property_id===go).map(d=>d.id)};
    homeJoinPlaces(go,keep);   // 082
    (DB.property_documents||[]).filter(d=>d.property_id===go).forEach(d=>{ d.property_id=keep; d.updated_at=now(); (DB.property_document_events||=[]).push({id:Date.now()+Math.random(),property_id:keep,document_id:d.id,actor:me.email,kind:'changed',at:now(),detail:{home:{from:go,to:keep}}}); }); put('appraisal_views','property_id',go);
    if(!holds.includes('appointment')) put('prelistings','property_id',go);   // a First visit, a check and a draft agreement never move
    let n=Math.max(0,...PP().filter(x=>x.property_id===keep).map(x=>x.position||0)); PP().filter(x=>x.property_id===go&&x.role!=='former'&&!dblThere(keep,x)).forEach(x=>{ x.property_id=keep; x.position=++n; PT_CAME(x,keep); if(formal) x.role='contact'; });
    CPL().filter(x=>x.property_id===go).forEach(x=>{ if(!CPL().some(y=>y.property_id===keep&&y.contact_id===x.contact_id&&y.role===x.role)) CPL().push(Object.assign({},x,{id:uid(),property_id:keep})); x.is_current=false; x.ended_on=x.ended_on||now().slice(0,10); });
    LD().filter(l=>l.property_id===go).forEach(l=>{ l.property_id=keep; l.place=K.address; if(!K.profile_only&&!l.became_file_at&&l.status==='open') l.became_file_at=now(); }); ['crm_tasks','crm_communication_links','crm_profiles'].forEach(t=>put(t,'property_id',go)); { const had=(DB.qa_answers||[]).filter(y=>y.property_id===keep).map(y=>y.question_key+'|'+(y.contact_id||''));   // words under a person or visit that stays (085): under the same person here, else the home
      (DB.qa_answers||[]).filter(x=>x.property_id===go&&!had.includes(x.question_key+'|'+(x.contact_id||''))).forEach(x=>{ x.property_id=keep; if(x.source_ref===go) x.source_ref=keep; if(x.question_key!=='wd_in_mind'||x.source_ref===keep) return;
        const vp=(DB.first_visit_people||[]).find(y=>y.id===x.source_ref), g=PP().find(y=>y.id===(vp?vp.property_person_id:x.source_ref)); if(g&&g.property_id===keep&&!vp) return; const to=g&&(g.property_id===keep?g:dblTwins(keep,g,true)[0]); x.source='tim'; x.source_ref=to?to.id:keep; }); } (DB.area_reports||[]).filter(x=>x.property_id===go).forEach(x=>{ x.property_id=keep; x.gave={}; }); PLK().filter(x=>x.property_id===go&&!(x.source==='property_people'&&PP().some(y=>y.id===x.source_id&&y.property_id===go))).forEach(x=>{ x.property_id=keep; });
    const po=G.profile_only; G.profile_only=false; const why=propRemoveBlock(go); if(why) return bad(why); shelfRpc('agent_property_shelve',{p_id:go,p_action:'remove'},me); const s=SHELF().find(x=>x.kind==='property'&&x.record_id===go); s.kept=Object.assign({},s.kept,{joined_to:keep,joined_address:K.address,joined:{to:keep,at:now(),by:me.email,profile_only:po,moved}}); return end(K.address); }
  const G=LD().find(x=>x.id===go),K=LD().find(x=>x.id===keep),o=[], st=CTK().find(x=>x.lead_id===go&&!x.done_at), both=CTK().some(x=>x.lead_id===keep&&!x.done_at); if(st&&both&&!/^report_trail:/.test(st.source||'')) o.push('next step '+st.title); CTK().filter(x=>x.lead_id===go&&(x.done_at||!both)).forEach(x=>{ x.lead_id=keep; });
  LPP().filter(x=>x.lead_id===go&&!LPP().some(y=>y.lead_id===keep&&y.contact_id===x.contact_id)).forEach(x=>{ x.lead_id=keep; x.connect_first=false; }); ['crm_communication_links','property_notes','report_signups','area_reports'].forEach(t=>put(t,'lead_id',go)); [G,K].forEach(l=>{ l.prospective_seller_at=dblRows('area_reports',r=>r.lead_id===l.id&&r.kind==='seller'&&r.sent_at).map(r=>r.sent_at).sort()[0]||null; });   // 098
  const w=PRF2().find(x=>x.lead_id===go); if(w){ if(!PRF2().some(x=>x.lead_id===keep)) w.lead_id=keep; else if(dblWant(w)) o.push('what they want: '+dblWant(w)); } if(norm(G.said)&&norm(K.said)&&norm(G.said)!==norm(K.said)) o.push('what was said: '+G.said.trim()); if(norm(G.came_from)&&norm(K.came_from)&&norm(G.came_from)!==norm(K.came_from)) o.push('came from '+G.came_from.trim()); if(String(G.notes||'').trim()) o.push('its notes: '+G.notes.trim());
  ['said','came_from','link','told_by','place'].forEach(f=>{ if(!String(K[f]||'').trim()) K[f]=G[f]||''; }); K.card_doc_id=K.card_doc_id||G.card_doc_id||null; if(o.length) K.notes=[K.notes||'','From the goal joined on '+dt+', '+o.join('; ').replace(/[. ]+$/,'')+'.'].filter(Boolean).join('\n'); K.updated_at=now(); leadStamp(keep);
  Object.assign(G,{status:'closed',closed_at:now(),closed_reason:'joined',closed_note:'Joined to the goal you kept, on '+dt,joined:{to:keep,at:now(),by:me.email},updated_at:now()}); return end(dblName(K.contact_id)); }
// ── 059: Leads pass 1 (mirrors migrations/059_leads.sql) ──
// leads, crm_relationships, crm_communications, crm_communication_links and crm_tasks: Tim reads them; only these functions write.
// A lead's property is a property row marked profile_only; it becomes the file when a first visit, disclosures check, appraisal,
// agreement or Questions before we meet is started on it (leadFileSync, from save(), as the after-insert trigger does). Nothing here
// writes property_people, prelistings or agreement_people.
const LEAD_TABLES=['leads','crm_relationships','crm_communications','crm_communication_links','crm_tasks','lead_people','crm_contact_changes','area_reports','area_report_copies','area_report_visits','diary_tag_changes','diary_answers','diary_accounts','diary_personal'];   // 061: lead_people; 072: crm_contact_changes; 080: area reports; 100: the diary's four
const LD=()=>(DB.leads||=[]), CRR=()=>(DB.crm_relationships||=[]), CCM=()=>(DB.crm_communications||=[]), CCL=()=>(DB.crm_communication_links||=[]), CTK=()=>(DB.crm_tasks||=[]);
const LEAD_RPCS=['agent_lead_create','agent_lead_save','agent_lead_person','agent_contact_save','agent_contact_method','agent_contact_owns','agent_lead_touch','agent_lead_step','agent_lead_close','agent_lead_reopen','agent_lead_connect','agent_lead_lockedon','agent_lead_council','agent_lead_note','agent_leads','agent_lead_get','agent_person_get','agent_people','agent_lead_people_for',
  // 061
  'agent_lead_people_add','agent_lead_people_set','agent_person_connect','agent_lead_use_record','agent_person_archive','agent_person_restore','agent_people_archived','agent_lead_want',
  // 063
  'agent_lead_card',
  // 068
  'agent_report_signups',
  // 069
  'agent_report_waiting','agent_report_relab_waiting','agent_report_relab_fill','agent_report_relab_tick','agent_report_follow','agent_report_moves',
  // 071 (review)
  'agent_report_text_stop','agent_report_text_start',
  // 072
  'agent_person_around','agent_person_change_undo','agent_person_pick'];
// 071 (review) text_stopped: the newest stop or lift note for the number decides (a stop wins a tie)
function textStopped(to){ const n=(DB.text_log||[]).filter(g=>g.to_norm===to&&g.status==='note'&&(g.purpose==='stop'||g.purpose==='stop_lifted'))
  .sort((x,y)=>x.created_at<y.created_at?1:x.created_at>y.created_at?-1:(x.purpose==='stop'?-1:1))[0]; return !!n&&n.purpose==='stop'; }
// 078 report_text_stop_mark: which stops stand behind a request (the number's stop notes and STOP replies, and when it was stopped), as one value
function textStops(to){ const L=DB.text_log||[], w=b=>{ const s=String(b||'').trim().toLowerCase(); return /^(stop|stop all|unsubscribe|end|cancel|quit|opt[ -]?out)[^a-z0-9]*$/.test(s)||(s.length<=40&&/\b(stop|unsubscribe)\b/.test(s))||/stop texting|stop sending|no more texts/.test(s); };
  return L.filter(g=>(g.status==='note'&&g.purpose==='stop'&&g.to_norm===to)||(g.status==='reply'&&w(g.body)&&(g.to_norm===to||L.some(o=>o.id===g.reply_to&&o.to_norm===to)))); }
function textStopMark(to,at){ return 'mark:'+[at||'',...textStops(to).map(g=>g.id).sort()].join('|'); }
// 078 report_text_last_stop: when the newest of them came
function textLastStop(to,at){ return [at,...textStops(to).map(g=>g.created_at)].filter(Boolean).sort((x,y)=>new Date(y)-new Date(x))[0]||null; }
// 069 report_trail_stop (the trigger on leads): a lead closed, made a file or connected has its open trail step ticked done
function reportTrailStop(){ (DB.crm_tasks||[]).forEach(t=>{ if(t.done_at||!/^report_trail:/.test(t.source||'')) return; const l=(DB.leads||[]).find(x=>x.id===t.lead_id);
  if(l&&(l.status!=='open'||l.became_file_at||l.connected_at)){ t.done_at=new Date().toISOString(); t.updated_at=t.done_at; } }); }
// 069 report_trail_next (deferred to the end of Tim's tap): a trail step ticked done makes the next, a week then a month after the sign-up
function reportTrailNext(l,t0){ const st=+String((t0||{}).source||'').split(':')[1], nx=st===1?7:st===7?30:0; if(!nx||!l) return;
  if(l.status!=='open'||l.became_file_at||l.connected_at) return;
  if((DB.crm_tasks||[]).some(t=>t.lead_id===l.id&&(!t.done_at||t.source==='report_trail:'+nx))) return;
  const s=(DB.report_signups||[]).filter(x=>x.lead_id===l.id).sort((a,b)=>a.created_at<b.created_at?-1:1)[0];
  const due=new Date(Math.max(Date.parse((s||l).created_at)+nx*864e5,Date.now()+3*864e5)).toISOString();
  DB.crm_tasks.push({id:uid(),title:(nx===7?'Week check: call ':'Month check: call ')+((s&&s.first_name)||'them'),due_at:due,done_at:null,contact_id:l.contact_id,property_id:l.property_id,source:'report_trail:'+nx,lead_id:l.id,created_at:stamp(),updated_at:now()}); }
// 069 report_addr_suburb and report_lives_in: where they live, for Tim (the typed address wins; else the ticked Relab home)
const rsSub=t=>String(t||'').trim().replace(/^(st\.?|saint)\s+/i,'Saint ');
// (second review) the last comma part that is a place name, a postcode at its end taken off, never the city, region or country; else the
// end of the address against the Sales library's suburbs (longest wins)
const RS_IGN=/^(dunedin|dunedin city|otago|south island|new zealand|nz|aotearoa)$/;
const rsNorm=t=>String(t||'').toLowerCase().replace(/[^a-z0-9]+/g,' ').trim();
// (third review) report_sub_key (Mount as Mt), report_suburb_lib (the library once: key to the name in the report's spelling) and
// report_lib_name (the library's own spelling when it has the place)
const rsKey=t=>rsNorm(t).replace(/\bmount\b/g,'mt');
function reportSuburbLib(){ const m={}; [...new Set((DB.market_sales||[]).map(r=>r.suburb).filter(Boolean))].sort().forEach(sb=>[rsKey(sb),rsKey(rsSub(sb))].forEach(k=>{ if(k&&!(k in m)) m[k]=rsSub(sb); })); return m; }
const rsLibName=(t,lib)=>{ const k=rsKey(rsSub(t)); return lib&&k in lib?lib[k]:rsSub(t); };
function reportAddrSuburb(a,lib){ a=String(a||'').slice(0,300); const ps=a.split(',');
  for(let i=ps.length-1;i>0;i--){ let x=ps[i].trim().replace(/\s+/g,' ');
    for(;;){ let m=x.replace(/\s*\b([0-9]{4}|dunedin city|otago|south island|new zealand|nz|aotearoa)$/i,'').trim();
      if(m===x&&/\s\bdunedin$/i.test(x)&&!/^(north|south|east|west|central)\s+dunedin$/i.test(x)) m=x.replace(/\s+dunedin$/i,'').trim();
      if(m===x) break; x=m; }
    if(/[a-z]{2}/i.test(x)&&!/[0-9]/.test(x)&&!RS_IGN.test(x.toLowerCase())) return rsLibName(x.slice(0,60),lib||reportSuburbLib()); }
  lib=lib||reportSuburbLib(); const n=rsKey(a), k=(' '+n).replace(/(\s(dunedin city|dunedin|otago|south island|new zealand|nz|aotearoa|[0-9]{4}))+$/,'').trim(); let best=null, bl=0;
  [n,k].forEach(v=>{ const w=v?v.split(' '):[]; for(let i=Math.max(0,w.length-6);i<w.length;i++){ const m=w.slice(i).join(' '); if(m in lib&&!RS_IGN.test(m)&&(m.length>bl||(m.length===bl&&lib[m]<best))){ best=lib[m]; bl=m.length; } } });
  return best||''; }
// (second review) one home however it is written: street types in one form, Flat or Unit dropped, a city, region, country or postcode at the end off
const RS_WORDS=[['street','st'],['saint','st'],['road','rd'],['avenue','ave'],['av','ave'],['place','pl'],['crescent','cres'],['cr','cres'],['terrace','tce'],['terr','tce'],['drive','dr'],['lane','ln'],['court','ct'],['highway','hwy'],['close','cl'],['grove','gr'],['parade','pde'],['square','sq'],['boulevard','blvd'],['esplanade','esp'],['mount','mt'],['flat',''],['unit',''],['apartment',''],['apt','']];
function reportAddrKey(p){ let a=' '+rsNorm(String(p||'').slice(0,300))+' '; RS_WORDS.forEach(([w,r])=>{ a=a.replace(new RegExp('\\b'+w+'\\b','g'),r); });
  // (third review) two number groups keep a mark between them (1/2 and 12 stay two homes)
  return a.replace(/(\s+(dunedin city|dunedin|otago|south island|new zealand|nz|aotearoa|[0-9]{4}))+\s*$/,'').replace(/([0-9][a-z]?)\s+(?=[0-9])/g,'$1/').replace(/ /g,''); }
function reportLivesIn(s,lib){ const f=s.relab_pick>=0?(s.relab_finds||[])[s.relab_pick]:null, fa=f?[f.address,f.suburb].filter(Boolean).join(', '):null, k=reportAddrKey;
  if(s.address) return {source:'typed',address:s.address,suburb:reportAddrSuburb(s.address,lib),other:fa&&k(fa)!==k(s.address)&&k(f.address)!==k(s.address)?fa:null};
  if(fa) return {source:'relab',address:fa,suburb:f.suburb?rsLibName(f.suburb,lib||reportSuburbLib()):''};
  if(s.relab_state==='none'||s.relab_pick===-1) return {source:'none'};
  if(s.relab_state==='found') return {source:'tick'};
  return {source:s.lead_id?'wait':'off'}; }
const ctRel=c=>(c&&c.relationship)||'contact', ctTemp=c=>(c&&c.temperature)||'dormant';
// lead_becomes_file(): each new first visit, check, appraisal, agreement or Questions before we meet on a profile-only property makes it the file
function leadFileSync(){ const first=!DB._lfs; const seen=(DB._lfs||={});
  ['first_visits','property_inspections','appraisal_views','agreements','prelistings'].forEach(t=>(DB[t]||[]).forEach(r=>{ const k=t+':'+r.id; if(seen[k]) return; seen[k]=1; if(first||!r.property_id) return;
    const p=PT().find(x=>x.id===r.property_id); if(p&&p.profile_only) p.profile_only=false;
    LD().filter(l=>l.property_id===r.property_id&&!l.became_file_at&&l.status==='open').forEach(l=>{ l.became_file_at=now(); l.updated_at=now(); }); })); }
const leadAddr=t=>String(t||'').replace(/\s+/g,' ').trim();
function leadPropertyFor(addr){ const a=leadAddr(addr); if(a.length>300) throw new Error('That address is too long');
  if(a.length>=3){ const p=PT().filter(x=>leadAddr(x.address).toLowerCase()===a.toLowerCase()).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?-1:1)[0]; if(p) return {id:p.id,made:false}; }
  const p=newProp(a.length>=3?a:''); p.profile_only=true; return {id:p.id,made:true}; }
const lTxt=(p,k,n)=>{ const v=String((p||{})[k]??'').replace(/[\u0000-\u001F\u007F]/g,' ').trim(); if(v.length>n) throw new Error('That is too long ('+n+' characters at most)'); return v; };
function leadMethod(cid,kind,value,label,got,where,on){ let v=String(value||'').trim(), k=kind; if(!v) return null;
  const digits=v.replace(/[^0-9+]/g,'').replace(/^\+64/,'0'); if(k==='phone'&&digits.startsWith('02')) k='mobile';
  if(!['email','mobile','phone','address','website','social'].includes(k)) throw new Error('Choose what kind of contact it is'); if(!['given','found'].includes(got)) throw new Error('Say whether it was given or found');
  if(k==='email'){ v=v.toLowerCase(); if(!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v)) throw new Error('Check the email address'); }
  const vn=k==='email'?v:['mobile','phone'].includes(k)?digits:v.toLowerCase(); let m=CM().find(x=>x.contact_id===cid&&x.kind===k&&x.value_norm===vn);
  if(!m){ m={id:uid(),contact_id:cid,kind:k,label:(label||'').trim()||null,value:v,value_norm:vn,is_primary:!CM().some(x=>x.contact_id===cid&&(x.kind===k||(['mobile','phone'].includes(k)&&['mobile','phone'].includes(x.kind)))),opted_out_at:null,bounced_at:null,source:'lead',got,found_where:got==='found'?((where||'').trim()||null):null,found_on:got==='found'?(on||now().slice(0,10)):null,created_at:stamp()}; CM().push(m); }
  else { m.got=m.got==null&&got==='given'?'given':m.got; m.label=m.label||((label||'').trim()||null); if(got==='found'&&m.got==='found'){ m.found_where=m.found_where||((where||'').trim()||null); m.found_on=m.found_on||(on||now().slice(0,10)); } }
  return m.id; }
const ctName=c=>(c&&(c.display_name||c.legal_name||c.preferred_name))||'';   // '' is "Name not known"
const leadPersonJson=cid=>{ const c=CT().find(x=>x.id===cid); if(!c) return null; return {id:c.id,name:ctName(c),legal_name:c.legal_name||null,preferred_name:c.preferred_name||null,relationship:ctRel(c),temperature:ctTemp(c),notes:c.notes||null,last_contacted_at:c.last_contacted_at||null,marketing_consent:c.marketing_consent||'unknown',
  methods:CM().filter(m=>m.contact_id===cid).sort((a,b)=>a.kind<b.kind?-1:a.kind>b.kind?1:(a.created_at<b.created_at?-1:1)).map(m=>{ const si=m.kind==='email'?ccSignin(c.id,m.value_norm):null;   // 072: the main mark, and a sign-in email with its places
    return {id:m.id,kind:m.kind,label:m.label||null,value:m.value,got:m.got||null,found_where:m.found_where||null,found_on:m.found_on||null,source:m.source||null,opted_out:!!m.opted_out_at,is_primary:!!m.is_primary,signin:!!si&&(si.pp.length+si.pl.length>0||(si.answers&&m.got!=='found')),places:si?si.places:null,answers:!!si&&si.answers&&m.got!=='found'}; }),   // (review) answers
  // 072: the full profile, and on_files (the places of the property file rows a name copy goes to)
  first_name:c.first_name??null,last_name:c.last_name??null,organisation_name:c.organisation_name??null,how_met:c.how_met??null,met_on:c.met_on??null,how_met_note:c.how_met_note??null,
  consent_source:c.consent_source??null,consent_at:c.consent_at??null,lead_source:c.lead_source??null,display_name:c.display_name??null,on_files:[...new Set(ccPPRows(c.id).map(o=>o.address))].sort(ccColl)}; };
// ── 072: Contact profiles (mirrors migrations/072_contact_profiles.sql) ──
// (review 5) addresses in order as live's database orders them (its collation is ICU en-US), not by code point
function ccColl(a,b){ return String(a??'').localeCompare(String(b??''),'en-US'); }
// crm_contact_changes: one row per change Tim makes to a person. Tim reads it (LEAD_TABLES); only these functions write it; rows never
// change. Each of the five functions runs as one transaction (ccTx): a refusal part way leaves nothing behind, as on the database.
const CCH=()=>(DB.crm_contact_changes||=[]);
const ccErr=(m,d)=>Object.assign(new Error(m),{details:d});   // a refusal with its detail ("person:<id>"), as raise ... using detail
const ccWho=c=>(c&&[c.display_name,c.legal_name,c.preferred_name].map(x=>String(x||'').trim()).find(Boolean))||'This person';
const ccLbl=v=>String(v??'').trim()?String(v).trim().slice(0,80):'none';
const ccDay=d=>{ if(!d) return null; const x=new Date(String(d).slice(0,10)+'T12:00:00Z'); return x.getUTCDate()+' '+['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][x.getUTCMonth()]+' '+x.getUTCFullYear(); };
const ccToday=()=>new Date().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
const ccNoonNZ=d=>{ let t=Date.parse(d+'T00:00:00Z'); if(+new Date(t).toLocaleString('en-NZ',{hour:'numeric',hour12:false,timeZone:'Pacific/Auckland'})===13) t-=36e5; return new Date(t).toISOString(); };   // noon in New Zealand that day
const ccDate=v=>{ const s=String(v??''); if(!/^\d{4}-\d{2}-\d{2}$/.test(s)||isNaN(Date.parse(s+'T00:00:00Z'))||new Date(s+'T00:00:00Z').toISOString().slice(0,10)!==s) throw new Error('Check the date'); return s; };
const CC_TEMP={dormant:'Dormant',warming:'Warming',timeframe:'Has a timeframe',in_transaction:'In a transaction'};
const CC_HOW={door_knocking:'Door knocking',open_home:'Open home',event:'Event',referral:'Referral',sales_report:'Sales report',online:'Online',letter:'Letter',phone:'Phone call',other:'Other'};
const CC_AS={partner:'Partner',family:'Family',referred_by:'Referred them',lawyer:'Lawyer',neighbour:'Neighbour',friend:'Friend',other:'Other'};
const CC_YES={opted_in:'Yes',opted_out:'No',unknown:'Not asked'};
const ccKind=(k,l)=>({email:'Email',mobile:'Mobile',phone:'Phone',address:'Postal address',website:'Website'})[k]||(String(l||'').trim()||'Social or message app');
const ccVn=(k,v)=>{ v=String(v||'').trim(); return k==='email'?v.toLowerCase():['mobile','phone'].includes(k)?v.replace(/[^0-9+]/g,'').replace(/^\+64/,'0'):v.toLowerCase(); };   // crm_norm_value
const ccNames=c=>({first:c.first_name??null,last:c.last_name??null,preferred:c.preferred_name??null,legal:c.legal_name??null,firm:c.organisation_name??null,display_name:c.display_name??null});
const ccRow=m=>m?JSON.parse(JSON.stringify(m)):{};
const ccWant=id=>{ const w=(DB.crm_profiles||[]).find(x=>x.id===id); return w?{id:w.id,contact_id:w.contact_id,lead_id:w.lead_id||null,type:w.profile_type,motivation:w.motivation??null,timeframe:w.timeframe??null,price_expectation:w.price_expectation??null,price_min:w.price_min??null,price_max:w.price_max??null,bedrooms_min:w.bedrooms_min??null,suburbs:w.suburbs||[],criteria:w.criteria||{},notes:w.notes??null}:{}; };
const ccOwn=id=>{ const x=CPL().find(y=>y.id===id); if(!x) return {}; const o=ccRow(x); delete o.updated_at; return o; };
function ccPut(cid,what,target,label,before,after,copies,undoOf,by){ const last=CCH().reduce((m,x)=>x.at>m?x.at:m,''); let at=new Date().toISOString(); if(at<=last) at=new Date(Date.parse(last)+1).toISOString();   // clock_timestamp: in order
  const r={id:uid(),contact_id:cid,at,by:String(by||'').slice(0,254),what,target:target||null,label:(String(label||'').trim()||'Changed').slice(0,400),before:before||{},after:after||{},copies:copies||[],undo_of:undoOf||null}; CCH().push(r); return r.id; }
function ccTx(fn){ const snap=JSON.stringify(DB); try{ const r=fn(); save(); return ok(r); }catch(e){ Object.keys(DB).forEach(k=>delete DB[k]); Object.assign(DB,JSON.parse(snap)); throw e; } }
const ccAddr=pid=>String((PT().find(p=>p.id===pid)||{}).address||'').trim();
// contact_signin: an email they sign in with (a current property_people row of theirs, or an open prelisting), its places, and whether a
// sent appraisal of one of those places lists it among its recipients
function ccSignin(cid,email){ const em=String(email||'').trim().toLowerCase(); if(!em) return {pp:[],pl:[],places:[],sent_appraisal:false,answers:false,pp_doubt:[],pl_doubt:[],skipped:[]};
  const pp=PLK().filter(x=>x.source==='property_people'&&x.contact_id===cid).map(x=>PP().find(r=>r.id===x.source_id)).filter(r=>r&&(r.role||'owner')!=='former'&&!propRemoved(r.property_id)&&String(r.email||'').trim().toLowerCase()===em);
  const pl=PLK().filter(x=>x.source==='prelisting'&&x.contact_id===cid).map(x=>(DB.prelistings||[]).find(r=>r.id===x.source_id)).filter(r=>r&&r.status!=='closed'&&String(r.contact_email||'').trim().toLowerCase()===em);
  const props=pp.map(r=>r.property_id).concat(pl.map(r=>r.property_id).filter(Boolean));
  const places=[...new Set(pp.map(r=>ccAddr(r.property_id)).concat(pl.map(r=>ccAddr(r.property_id)||String(r.address||'').trim())).filter(Boolean))].sort(ccColl);
  // (review 2) the rows whose link waits on person_find's "The same email belongs to more than one person." (its words exactly): an email
  // copy leaves them as they are; skipped is their places
  const dbt=src=>r=>PLK().some(l=>l.source===src&&l.source_id===r.id&&l.doubt===CC_SAME_EMAIL&&!l.resolved_at), dpp=pp.filter(dbt('property_people')), dpl=pl.filter(dbt('prelisting'));
  const skipped=[...new Set(dpp.map(r=>ccAddr(r.property_id)||'their property').concat(dpl.map(r=>ccAddr(r.property_id)||String(r.address||'').trim()||'their property')))].sort(ccColl);
  return {pp:pp.map(r=>r.id),pl:pl.map(r=>r.id),places,sent_appraisal:(DB.appraisal_snapshots||[]).some(s=>props.includes(s.property_id)&&(s.recipients||[]).some(r=>String((r||{}).email||'').trim().toLowerCase()===em)),
    answers:ccAnswers(cid),pp_doubt:dpp.map(r=>r.id),pl_doubt:dpl.map(r=>r.id),skipped}; }   // (review) contact_has_answers: any email of theirs not marked found reads their answers (qa_mine)
const CC_SAME_EMAIL='The same email belongs to more than one person. Check this is the right one.';
// (review 2) contact_email_other: an email on another person's record (not archived) is refused, with their id, wherever Tim gives it
// (review 3) contact_email_holder: who that is (none: null), so Undo is not offered where it would be refused
const ccEmailHolder=(cid,em)=>{ em=String(em||'').trim().toLowerCase(); if(!em) return null;
  return CT().filter(o=>o.id!==cid&&!o.archived_at&&CM().some(y=>y.contact_id===o.id&&y.kind==='email'&&y.value_norm===em)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?-1:(x.created_at||'')>(y.created_at||'')?1:(x.id<y.id?-1:1))[0]||null; };
const ccEmailOther=(cid,em)=>{ const o=ccEmailHolder(cid,em); if(o) throw ccErr("That email is on "+ccWho(o)+"'s record",'person:'+o.id); };
// (review 3) contact_legal_on_file: the place of a row linked to them whose next save would fill an emptied legal name again (person_link).
// (review 4) Exactly those rows: a current property file row (a doubted one too) not from an appraisal (coalesce(name_from, source, ''):
// only null falls through, as in SQL), their lawyer details (a lawyer link linked to them, the file not removed), and (review 5) every
// agreement row linked to them through person_links (signed or not, whatever the agreement's status: person_link_ap and
// agreement_person_after run on those too; agreement_people.contact_id is not read); each with a name of one person (an empty legal name
// never counts). copies (an Undo's): the file rows as they will be once those go back. Answers "the property file for <address>",
// "the lawyer details on the agreement for <address>" or "the agreement for <address>"; null when none.
function ccLegalOnFile(cid,copies){ const cp=copies||[], hit=(r,f,eq)=>cp.find(e=>e.table==='property_people'&&e.id===r.id&&e.field===f&&eq(e));
  const agAddr=g=>ccAddr(g&&g.property_id)||String((g&&g.address)||'').trim()||'their property', AG=id=>(DB.agreements||[]).find(g=>g.id===id);
  const pp=PLK().filter(x=>x.source==='property_people'&&x.contact_id===cid).map(x=>PP().find(r=>r.id===x.source_id)).filter(r=>r&&(r.role||'owner')!=='former'&&!propRemoved(r.property_id))
    .map(r=>{ const l=hit(r,'legal_name',e=>e.new===r.legal_name), n=hit(r,'name_from',e=>(e.new??null)===(r.name_from??null)), nf=n?(n.old??null):(r.name_from??null), address=ccAddr(r.property_id)||'their property';
      return {k:1,address,place:'the property file for '+address,pos:r.position||0,id:r.id,nm:l?(l.old??''):r.legal_name,informal:(nf??r.source??'')==='appraisal'}; });
  const ll=PLK().filter(x=>x.source==='lawyer_link'&&x.contact_id===cid).map(x=>(DB.lawyer_links||[]).find(r=>r.id===x.source_id)).filter(r=>r&&AG(r.agreement_id)&&!propRemoved(AG(r.agreement_id).property_id))
    .map(r=>{ const address=agAddr(AG(r.agreement_id)); return {k:2,address,place:'the lawyer details on the agreement for '+address,pos:0,id:r.id,nm:r.lawyer_name,informal:false}; });
  const ap=PLK().filter(l=>l.source==='agreement_people'&&l.contact_id===cid).map(l=>(DB.agreement_people||[]).find(x=>x.id===l.source_id))
    .filter(x=>x&&AG(x.agreement_id))
    .map(x=>{ const address=agAddr(AG(x.agreement_id)); return {k:3,address,place:'the agreement for '+address,pos:x.position||0,id:x.id,nm:x.legal_name,informal:false}; });
  const nm=o=>String(o.nm??'').replace(/\s+/g,' ').trim();
  const rows=pp.concat(ll,ap).filter(o=>nm(o)&&!joint(nm(o))&&!o.informal)
    .sort((a,b)=>a.k-b.k||ccColl(a.address,b.address)||a.pos-b.pos||(a.id<b.id?-1:a.id>b.id?1:0));
  return rows.length?rows[0].place:null; }
const ccAnswers=cid=>(DB.qa_answers||[]).some(x=>x.contact_id===cid);
// (review) contact_bool: a yes or no that isn't one is a plain refusal
const ccBool=(p,k)=>{ const v=(p&&typeof p==='object'&&!Array.isArray(p))?p[k]:undefined; if(v==null) return null; if(typeof v==='boolean') return v;
  const t=String(typeof v==='number'?v:typeof v==='string'?v:'x').trim().toLowerCase(); if(['t','true','y','yes','on','1'].includes(t)) return true; if(['f','false','n','no','off','0'].includes(t)) return false;
  throw new Error("Something in that request wasn't right"); };
// (review) contact_pin and contact_unpin: Tim's say on a file row (matched_by 'tim') only while a copy is written; then the link's own match
// (matched_by and its doubt) back as it was, once the row's trigger (sharedSync here) has run
const ccPin=lk=>{ if(!lk) return null; const sv={lk,matched_by:lk.matched_by,doubt:lk.doubt??null,doubt_contact_id:lk.doubt_contact_id??null,resolved_at:lk.resolved_at??null,resolved_by:lk.resolved_by??null}; ccTim(lk); return sv; };
const ccUnpin=(pins,cid)=>{ sharedSync(); (pins||[]).forEach(sv=>{ if(sv&&sv.lk.contact_id===cid) Object.assign(sv.lk,{matched_by:sv.matched_by,doubt:sv.doubt,doubt_contact_id:sv.doubt_contact_id,resolved_at:sv.resolved_at,resolved_by:sv.resolved_by}); }); };
// contact_ap_open: an unsigned row of an agreement still in progress with this email, linked to them: its address
function ccApOpen(cid,email){ const em=String(email||'').trim().toLowerCase(); if(!em) return null;
  const o=(DB.agreement_people||[]).filter(x=>!x.signed_at&&String(x.email||'').trim().toLowerCase()===em&&(x.contact_id===cid||PLK().some(l=>l.source==='agreement_people'&&l.source_id===x.id&&l.contact_id===cid)))
    .map(x=>(DB.agreements||[]).find(g=>g.id===x.agreement_id)).filter(g=>g&&!['countersigned','ended','cancelled'].includes(g.status)).sort((p,q)=>(p.created_at||'')<(q.created_at||'')?-1:1)[0];
  return o?(ccAddr(o.property_id)||'their property'):null; }
// contact_pp_rows: the property file rows a copy may go to (linked to them, role not former, the file not removed, and (review) the link
// not waiting on a "Same person?" doubt)
const ccPPRows=cid=>PLK().filter(x=>x.source==='property_people'&&x.contact_id===cid&&!(x.doubt&&!x.resolved_at)).map(x=>({link:x,r:PP().find(r=>r.id===x.source_id)})).filter(o=>o.r&&(o.r.role||'owner')!=='former'&&!propRemoved(o.r.property_id))
  .map(o=>Object.assign(o,{address:ccAddr(o.r.property_id)||'their property'})).sort((a,b)=>ccColl(a.address,b.address)||(a.r.position||0)-(b.r.position||0));
const ccTim=lk=>{ if(lk&&lk.matched_by!=='tim'){ lk.matched_by='tim'; lk.updated_at=now(); } };
// a copy runs the row's trigger (person_link, sharedSync here), which may fill the person's names from the file: put back as they were
function ccKeepNames(cid,n){ sharedSync(); const c=CT().find(x=>x.id===cid); if(!c) return; c.legal_name=n.legal; c.preferred_name=n.preferred; if(n.display_name!=null) c.display_name=n.display_name; }
// contact_names_apply: first, last, preferred, legal, firm; copies of a changed legal or preferred name onto their file rows, first
function ccNamesApply(cid,nm,copies,display,undo){ if(!nm||typeof nm!=='object'||Array.isArray(nm)) throw new Error('Nothing to save');
  const c=CT().find(x=>x.id===cid), f=lTxt(nm,'first',200), l=lTxt(nm,'last',200), pr=lTxt(nm,'preferred',200), lg=lTxt(nm,'legal',200), fm=lTxt(nm,'firm',200);
  const dn=display!=null?display:(f+' '+l).replace(/\s+/g,' ').trim();
  if(!dn&&!undo) throw new Error('Add their name'); if(lg&&joint(lg)) throw new Error("One person's name only");
  const b=ccNames(c), a={first:f||null,last:l||null,preferred:pr||null,legal:lg||null,firm:fm||null,display_name:dn};
  if(same(a,b)) return {changed:false,before:b,after:a,copies:[],places:[]};
  // (review 3) an emptied legal name would be filled again from a row linked to them: refused (review 4: the same rows for an edit and an
  // Undo, whose copies are already back)
  if(b.legal!=null&&a.legal==null){ const wh=ccLegalOnFile(cid); if(wh) throw new Error('Their legal name is on '+wh+'. Change it to the right name instead of clearing it.'); }
  const cps=[], places=[], pins=[];
  if(copies&&(a.legal!==b.legal||a.preferred!==b.preferred)){ ccPPRows(cid).forEach(({r,link,address})=>{
      const nl=a.legal!==b.legal&&a.legal!=null&&r.legal_name!==a.legal?a.legal:null, np=a.preferred!==b.preferred&&(r.pref_name??null)!==(a.preferred||'')?(a.preferred||''):null;
      if(nl==null&&np==null) return; pins.push(ccPin(link));
      if(nl!=null){ cps.push({table:'property_people',id:r.id,field:'legal_name',old:r.legal_name??null,new:nl,address}); if(r.name_from!=='tim') cps.push({table:'property_people',id:r.id,field:'name_from',old:r.name_from??null,new:'tim',address}); r.legal_name=nl; r.name_from='tim'; }
      if(np!=null){ cps.push({table:'property_people',id:r.id,field:'pref_name',old:r.pref_name??null,new:np,address}); r.pref_name=np; }
      r.updated_at=now(); places.push(address); });
    if(pins.length) ccUnpin(pins,cid); }   // the file rows' triggers run before the person is written, as on the database; then each link's own match back
  Object.assign(c,{first_name:a.first,last_name:a.last,preferred_name:a.preferred,legal_name:a.legal,organisation_name:a.firm,display_name:dn,updated_at:now()});
  return {changed:true,before:b,after:a,copies:cps,places:[...new Set(places)].sort(ccColl)}; }
function ccNamesLabel(b,a){ const p=[], j=(x,y)=>[x,y].filter(v=>v!=null).join(' / ');
  if(a.display_name!==b.display_name) p.push('Name: '+ccLbl(b.display_name)+' to '+ccLbl(a.display_name));
  else if(a.first!==b.first||a.last!==b.last) p.push('First and last name: '+ccLbl(j(b.first,b.last))+' to '+ccLbl(j(a.first,a.last)));
  if(a.preferred!==b.preferred) p.push('Likes to be called: '+ccLbl(b.preferred)+' to '+ccLbl(a.preferred));
  if(a.legal!==b.legal) p.push('Legal name: '+ccLbl(b.legal)+' to '+ccLbl(a.legal));
  if(a.firm!==b.firm) p.push('Firm: '+ccLbl(b.firm)+' to '+ccLbl(a.firm));
  return p.join('; ')||'Names changed'; }
// contact_method_edit: the checks of lead_method; refusals; a sign-in email needs confirm; copies onto the file and open prelistings
function ccMethodEdit(cid,id,value,label,confirm,copies){ const c=CT().find(x=>x.id===cid), m=CM().find(x=>x.id===id&&x.contact_id===cid); if(!m) throw new Error('Not found');
  const cc=t=>String(t??'').replace(/[\u0000-\u001F\u007F]/g,' ').trim();   // (review) control characters become spaces, as in notes
  let v=cc(value); const lb=cc(label)||null; if(!v) throw new Error('Type it first'); if(v.length>300||(lb||'').length>60) throw new Error('That is too long');
  let k=m.kind; if(['mobile','phone'].includes(k)) k=ccVn('mobile',v).startsWith('02')?'mobile':'phone';
  if(k==='email'){ v=v.toLowerCase(); if(!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v)) throw new Error('Check the email address'); }
  const vn=ccVn(k,v), b=ccRow(m);
  if(k===m.kind&&v===m.value&&lb===(m.label??null)) return {changed:false,before:b,after:b};
  if(CM().some(y=>y.contact_id===cid&&y.kind===k&&y.value_norm===vn&&y.id!==m.id)) throw new Error('They already have this');
  if(k==='email'&&vn!==m.value_norm) ccEmailOther(cid,vn);
  let si=null;
  if(m.kind==='email'&&vn!==m.value_norm){ const ag=ccApOpen(cid,m.value_norm); if(ag) throw new Error(ccWho(c)+' has an agreement in progress for '+ag+'. Change their email on the agreement first.');
    si=ccSignin(cid,m.value_norm); const ans=si.answers&&m.got!=='found';   // (review) this email reads their answers
    if((si.pp.length+si.pl.length||ans)&&!confirm) return {needs_confirm:'signin',places:si.places,sent_appraisal:si.sent_appraisal,answers:ans,skipped:copies?si.skipped:[]}; }
  const n0=ccNames(c); Object.assign(m,{kind:k,value:v,value_norm:vn,label:lb}); const a=ccRow(m), cps=[], places=[], pins=[];
  // (review 2) not onto a row whose link waits on "The same email belongs to more than one person"
  if(copies&&si){ si.pp.filter(x=>!si.pp_doubt.includes(x)).forEach(x=>{ const r=PP().find(y=>y.id===x), address=ccAddr(r.property_id)||'their property'; pins.push(ccPin(PLK().find(l=>l.source==='property_people'&&l.source_id===x)));
      if(String(r.email||'').trim().toLowerCase()===b.value_norm){ cps.push({table:'property_people',id:x,field:'email',old:r.email,new:v,address}); r.email=v; r.updated_at=now(); places.push(address); } });
    si.pl.filter(x=>!si.pl_doubt.includes(x)).forEach(x=>{ const r=(DB.prelistings||[]).find(y=>y.id===x), address=ccAddr(r.property_id)||r.address; pins.push(ccPin(PLK().find(l=>l.source==='prelisting'&&l.source_id===x)));
      if(String(r.contact_email||'').trim().toLowerCase()===b.value_norm){ cps.push({table:'prelistings',id:x,field:'contact_email',old:r.contact_email,new:v,address}); r.contact_email=v; places.push(address); } }); }
  if(copies&&['mobile','phone'].includes(b.kind)&&vn!==b.value_norm) ccPPRows(cid).filter(o=>String(o.r.phone||'').trim()&&ccVn('phone',o.r.phone)===b.value_norm).forEach(({r,link,address})=>{ pins.push(ccPin(link));
    cps.push({table:'property_people',id:r.id,field:'phone',old:r.phone,new:v,address}); r.phone=v; r.updated_at=now(); places.push(address); });
  if(cps.length) ccKeepNames(cid,n0); if(pins.length) ccUnpin(pins,cid);
  return {changed:true,before:b,after:a,copies:cps,places:[...new Set(places)].sort(ccColl)}; }
// contact_method_remove: any source, except a sign-in email or one on an agreement in progress; a number comes off the file too
function ccMethodRemove(cid,id,copies){ const c=CT().find(x=>x.id===cid), m=CM().find(x=>x.id===id&&x.contact_id===cid); if(!m) throw new Error('Not found');
  if(m.kind==='email'){ const ag=ccApOpen(cid,m.value_norm); if(ag) throw new Error(ccWho(c)+' has an agreement in progress for '+ag+'. Change their email on the agreement first.');
    const si=ccSignin(cid,m.value_norm); if(si.pp.length+si.pl.length) throw new Error(ccWho(c)+' uses this email for their property pages. Change it to their new email instead, or take them off the property file.'); }
  const b=ccRow(m), n0=ccNames(c), cps=[], places=[], pins=[]; DB.crm_contact_methods=CM().filter(x=>x!==m);
  // (review) the main one gone: the oldest left in its group is the main one now
  let nx=null; const grp=y=>y.contact_id===cid&&(y.kind===m.kind||(['mobile','phone'].includes(m.kind)&&['mobile','phone'].includes(y.kind)));
  if(m.is_primary&&!CM().some(y=>grp(y)&&y.is_primary)){ const o=CM().filter(grp).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?-1:(x.created_at||'')>(y.created_at||'')?1:(x.id<y.id?-1:1))[0]; if(o){ o.is_primary=true; nx=o.id; } }
  if(copies&&['mobile','phone'].includes(m.kind)) ccPPRows(cid).filter(o=>String(o.r.phone||'').trim()&&ccVn('phone',o.r.phone)===m.value_norm).forEach(({r,link,address})=>{ pins.push(ccPin(link));
    cps.push({table:'property_people',id:r.id,field:'phone',old:r.phone,new:'',address}); r.phone=''; r.updated_at=now(); places.push(address); });
  if(cps.length) ccKeepNames(cid,n0); if(pins.length) ccUnpin(pins,cid);
  return {before:b,copies:cps,places:[...new Set(places)].sort(ccColl),promoted:nx}; }
// contact_copies_back: each recorded copy that still holds what the change wrote, on a row still linked to them, goes back
function ccCopiesBack(cid,copies){ const n0=ccNames(CT().find(x=>x.id===cid)), done=[], pins=[];
  (copies||[]).forEach(e=>{ let n=0;
    if(e.table==='property_people'){ const lk=PLK().find(l=>l.source==='property_people'&&l.source_id===e.id&&l.contact_id===cid), r=PP().find(y=>y.id===e.id);
      if(lk&&r){ if(!pins.some(s=>s.lk===lk)) pins.push(ccPin(lk)); if(e.field==='name_from'){ if((r.name_from??null)===(e.new??null)){ r.name_from=e.old??null; n=1; } } else if(['legal_name','pref_name','email','phone'].includes(e.field)&&r[e.field]===e.new){ r[e.field]=e.old??''; n=1; } if(n) r.updated_at=now(); } }
    else if(e.table==='prelistings'&&e.field==='contact_email'){ const lk=PLK().find(l=>l.source==='prelisting'&&l.source_id===e.id&&l.contact_id===cid), r=(DB.prelistings||[]).find(y=>y.id===e.id);
      if(lk&&r){ if(!pins.some(s=>s.lk===lk)) pins.push(ccPin(lk)); if(r.contact_email===e.new){ r.contact_email=e.old??''; n=1; } } }
    if(n) done.push(Object.assign({},e,{old:e.new,new:e.old})); });
  if(done.length) ccKeepNames(cid,n0); if(pins.length) ccUnpin(pins,cid); return done; }
const ccGroup=x=>['names','temperature','how_met','consent','notes'].includes(x.what)?x.what:x.what==='want'?'want:'+((x.after||{}).type||(x.before||{}).type||''):x.what.replace(/_.*$/,'')+':'+(x.target||'');
function ccState(cid,what,target){ const c=CT().find(x=>x.id===cid)||{};
  if(what==='names') return ccNames(c); if(what==='temperature') return {temperature:ctTemp(c)}; if(what==='how_met') return {how:c.how_met??null,on:c.met_on??null,note:c.how_met_note??null};
  if(what==='consent') return {state:c.marketing_consent||'unknown',how:c.consent_source??null,at:c.consent_at??null}; if(what==='notes') return {notes:c.notes??null}; if(what==='want') return ccWant(target);
  if(/^method/.test(what)) return ccRow(CM().find(m=>m.id===target&&m.contact_id===cid));
  if(/^owns/.test(what)){ const x=CPL().find(y=>y.id===target); return x&&x.contact_id===cid?ccOwn(x.id):{}; }
  return ccRow(CRR().find(r=>r.id===target&&(r.from_contact_id===cid||r.to_contact_id===cid))); }
function ccFits(ch){ const s=ccState(ch.contact_id,ch.what,ch.target)||{}, a=ch.after||{}, has=Object.keys(s).length>0;
  switch(ch.what){ case 'method_add': return has&&s.kind===a.kind&&s.value_norm===a.value_norm; case 'method_edit': return has&&s.kind===a.kind&&s.value===a.value&&(s.label??null)===(a.label??null);
    case 'method_main': return has&&!!s.is_primary; case 'method_opt_out': return has&&(s.opted_out_at??null)===(a.opted_out_at??null); case 'method_given': return has&&(s.got??null)===(a.got??null);
    case 'method_remove': case 'owns_remove': case 'around_remove': return !has; case 'owns_add': return has&&same(s,a); case 'around_add': return has; default: return same(s,a); } }
// contact_change_open: the newest change of its thing, still as it made it (else "This was changed again since")
function ccOpen(id){ const ch=CCH().find(x=>x.id===id); if(!ch||ch.undo_of) return false; if(CCH().some(u=>u.undo_of===ch.id)) return false;
  const g=ccGroup(ch); if(CCH().some(x=>x.contact_id===ch.contact_id&&x.at>ch.at&&x.id!==ch.id&&ccGroup(x)===g)) return false; return ccFits(ch); }
// contact_change_can_undo: open, and (review 3) not one its Undo would refuse: an email it gives back on someone else's record now, or a
// legal name it empties that a row linked to them would fill again once its copies are back; (review 4) nor for taking off people around
// them someone archived since
function ccCanUndo(id){ if(!ccOpen(id)) return false; const ch=CCH().find(x=>x.id===id), b=ch.before||{}, a=ch.after||{};
  if(['method_edit','method_remove'].includes(ch.what)&&b.kind==='email'&&String(b.value||'').trim().toLowerCase()!==String(a.value||'').trim().toLowerCase()&&ccEmailHolder(ch.contact_id,b.value)) return false;
  if(ch.what==='names'&&b.legal==null&&a.legal!=null&&ccLegalOnFile(ch.contact_id,ch.copies)) return false;
  if(ch.what==='around_remove'&&CT().some(o=>o.archived_at&&o.id!==ch.contact_id&&(o.id===b.from_contact_id||o.id===b.to_contact_id))) return false;
  return true; }
// person_carry_no (083): the newer record's no, put on the kept one; true when their yes to emails became a no (the locks: see the race test)
function personCarryNo(dup,to,by){ const d=CT().find(x=>x.id===dup), t=CT().find(x=>x.id===to); if(!d||!t||d===t) return false; const grp=k=>['mobile','phone'].includes(k)?'number':k, st=t.status||'active', up=['active','inactive'].includes(st);
  const outs=CM().filter(x=>x.contact_id===d.id&&x.opted_out_at).sort((x,y)=>x.opted_out_at<y.opted_out_at?-1:1), em=outs.find(x=>x.kind==='email'), dnc=d.status==='do_not_contact';
  outs.filter(x=>x.value_norm).forEach(x=>CM().filter(m=>m.contact_id===t.id&&!m.opted_out_at&&m.value_norm===x.value_norm&&grp(m.kind)===grp(x.kind)).forEach(m=>{ m.opted_out_at=x.opted_out_at; }));
  if(dnc&&up) t.status='do_not_contact'; const was=t.marketing_consent||'unknown'; if(was==='opted_out') return false; let how=null, at=null;
  if(d.marketing_consent==='opted_out'){ how=(d.consent_source||'').trim()||null; at=d.consent_at; }
  else if((was==='opted_in'&&(em||dnc))||(dnc&&!up&&st!=='do_not_contact')){ how='From the record joined on '+ccDay(ccToday())+': '+(em?'no to emails at '+em.value:'do not contact'); at=em&&em.opted_out_at; } else return false;
  const wb={state:was,how:t.consent_source??null,at:t.consent_at??null}, wa={state:'opted_out',how:how&&how.slice(0,200),at:at||new Date().toISOString()}; Object.assign(t,{marketing_consent:wa.state,consent_source:wa.how,consent_at:wa.at,updated_at:now()});
  ccPut(t.id,'consent',null,'Emails from you: '+CC_YES[was]+' to No'+(wa.how?', '+wa.how:'')+', '+ccDay(new Date(wa.at).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'})),wb,wa,[],null,by); return was==='opted_in'; }
// agent_contact_save: name, notes and want as before; names, temperature, how_met and consent new; each change kept
function ccContactSave(a,me){ const c=CT().find(x=>x.id===a.p_contact&&!x.archived_at); if(!c) throw new Error('Person not found'); let p=a.p;
  if(!p||typeof p!=='object'||Array.isArray(p)) throw new Error('Nothing to save'); p=Object.assign({},p);
  if('name' in p&&!lTxt(p,'name',200)) throw new Error('Add their name');
  const by=me.email, c0=ccNames(c), notes0=c.notes??null; let copied=[];
  if('names' in p) delete p.name;   // the full names win over the single name
  if('name' in p) c.display_name=lTxt(p,'name',200);
  // 061 (T2): notes a join made longer than the limit can be saved again or shortened, never grown past what is stored
  if('notes' in p){ const nv=String(p.notes??'').replace(/[\u0000-\u001F\u007F]/g,' ').trim(); if(nv.length>20000&&nv.length<=String(c.notes||'').length) c.notes=nv; else c.notes=lTxt(p,'notes',20000)||null; }
  if(c.display_name!==c0.display_name) ccPut(c.id,'names',null,ccNamesLabel(c0,ccNames(c)),c0,ccNames(c),[],null,by);
  if('names' in p){ const r=ccNamesApply(c.id,p.names,true,null,false); if(r.changed){ ccPut(c.id,'names',null,ccNamesLabel(r.before,r.after),r.before,r.after,r.copies,null,by); copied=copied.concat(r.places); } }
  if((c.notes??null)!==notes0) ccPut(c.id,'notes',null,notes0==null?'Notes added':c.notes==null?'Notes cleared':'Notes changed',{notes:notes0},{notes:c.notes??null},[],null,by);
  const w=p.want; if(w&&typeof w==='object'){ const t=w.type; if(!['seller','buyer'].includes(t)) throw new Error('Say whether this is what they want to sell or to buy');
    const P=(DB.crm_profiles||=[]); let r=P.find(x=>x.contact_id===c.id&&x.profile_type===t&&x.source==='lead'&&!x.lead_id); const wb=r?ccWant(r.id):{}; if(!r) P.push(r={id:uid(),contact_id:c.id,profile_type:t,status:'active',source:'lead',created_at:now()});
    const num=(v,re)=>re.test(String(v??''))?+v:null, subs=(Array.isArray(w.suburbs)?w.suburbs:[]).map(x=>String(x).trim()).filter(Boolean);
    Object.assign(r,{property_id:null,motivation:t==='seller'?(lTxt(w,'motivation',1000)||null):null,timeframe:t==='seller'?(lTxt(w,'timeframe',200)||null):null,price_expectation:t==='seller'?num(w.price_expectation,/^[0-9]{1,9}$/):null,
      price_min:t==='buyer'?num(w.price_min,/^[0-9]{1,9}$/):null,price_max:t==='buyer'?num(w.price_max,/^[0-9]{1,9}$/):null,bedrooms_min:t==='buyer'?num(w.bedrooms_min,/^[0-9]{1,2}$/):null,suburbs:t==='buyer'?subs:[],criteria:t==='buyer'?{note:lTxt(w,'note',2000)}:{},notes:t==='seller'?(lTxt(w,'note',2000)||null):null,updated_at:now()});
    // qa_from_profile: a seller want goes to the question bank as Tim's note, with no property (059 saves a lead's want with none)
    if(t==='seller'){ qaPut('motivation',null,c.id,r.motivation,'seller_profile',r.id,false,me.email); qaPut('timing',null,c.id,r.timeframe,'seller_profile',r.id,false,me.email); qaPut('price_thoughts',null,c.id,r.price_expectation,'seller_profile',r.id,false,me.email); }
    const wa=ccWant(r.id); if(!same(wa,wb)) ccPut(c.id,'want',r.id,(t==='seller'?'What they want (selling) ':'What they want (buying) ')+(Object.keys(wb).length?'changed':'added'),wb,wa,[],null,by); }
  if('temperature' in p){ const v=String(p.temperature??''); if(!CC_TEMP[v]) throw new Error('Choose how warm they are'); const t0=ctTemp(c);
    if(v!==t0){ c.temperature=v; ccPut(c.id,'temperature',null,'Temperature: '+CC_TEMP[t0]+' to '+CC_TEMP[v],{temperature:t0},{temperature:v},[],null,by); } }
  if('how_met' in p){ const hx=p.how_met; if(!hx||typeof hx!=='object'||Array.isArray(hx)) throw new Error('Nothing to save'); const v=String(hx.how??'')||null; if(v&&!CC_HOW[v]) throw new Error('Choose how you met');
    const d=v&&String(hx.on??'')?ccDate(hx.on):null, wb={how:c.how_met??null,on:c.met_on??null,note:c.how_met_note??null};
    Object.assign(c,{how_met:v,met_on:v?d:null,how_met_note:v?(lTxt(hx,'note',200)||null):null}); const wa={how:c.how_met,on:c.met_on,note:c.how_met_note};
    if(!same(wa,wb)) ccPut(c.id,'how_met',null,'How you met: '+(CC_HOW[wb.how]||'Not noted')+(wb.on?', '+ccDay(wb.on):'')+' to '+(CC_HOW[v]||'Not noted')+(c.met_on?', '+ccDay(c.met_on):''),wb,wa,[],null,by); }
  if('consent' in p){ const hx=p.consent; if(!hx||typeof hx!=='object'||Array.isArray(hx)) throw new Error('Nothing to save'); const v=String(hx.state??''); if(!CC_YES[v]) throw new Error('Choose yes, no or not asked');
    const d=v!=='unknown'&&String(hx.on??'')?ccDate(hx.on):ccToday(), wb={state:c.marketing_consent||'unknown',how:c.consent_source??null,at:c.consent_at??null};
    Object.assign(c,{marketing_consent:v,consent_source:v==='unknown'?null:lTxt(hx,'how',200),consent_at:v==='unknown'?null:ccNoonNZ(d)}); const wa={state:v,how:c.consent_source,at:c.consent_at};
    if(!same(wa,wb)) ccPut(c.id,'consent',null,'Emails from you: '+CC_YES[wb.state]+' to '+CC_YES[v]+(v!=='unknown'?(c.consent_source?', '+c.consent_source:'')+', '+ccDay(d):''),wb,wa,[],null,by); }
  c.updated_at=now(); const out=Object.assign({},c,{copied_to:[...new Set(copied)].sort(ccColl)}); delete out.custom; delete out.external_ids; return out; }
// agent_contact_method: add, given_now and remove (now any source); edit, main and opt_out new; each change kept with the whole row
function ccMain(c,m,by){ const grp=x=>x.contact_id===c.id&&(x.kind===m.kind||(['mobile','phone'].includes(m.kind)&&['mobile','phone'].includes(x.kind)));   // contact_method_main
  const prev=CM().filter(x=>x.is_primary&&x.id!==m.id&&grp(x)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?-1:1)[0];
  if(m.is_primary&&!prev) return ccRow(m);
  const b=Object.assign(ccRow(m),{was_main:prev?prev.id:null}); CM().filter(grp).forEach(x=>{ x.is_primary=x.id===m.id; });
  ccPut(c.id,'method_main',m.id,'Main '+ccKind(m.kind,m.label).toLowerCase()+': '+ccLbl(m.value),b,ccRow(m),[],null,by); return ccRow(m); }
function ccOptOut(c,m,on,by){ if(on==null) throw new Error('Say whether they opted out');   // contact_method_optout
  if(!!m.opted_out_at===on) return ccRow(m); const b=ccRow(m); m.opted_out_at=on?now():null;
  ccPut(c.id,'method_opt_out',m.id,(on?'Opted out: ':'Opted back in: ')+ccKind(m.kind,m.label)+' '+ccLbl(m.value),b,ccRow(m),[],null,by); return ccRow(m); }
function ccContactMethod(a,me){ const c=CT().find(x=>x.id===a.p_contact&&!x.archived_at); if(!c) throw new Error('Person not found'); const p=a.p||{}, by=me.email, mine=id=>CM().find(x=>x.id===id&&x.contact_id===c.id);
  const rm=!!ccBool(p,'remove');
  if(ccBool(p,'given_now')){ const m=mine(p.id); if(!m||m.got!=='found') throw new Error('Only a found way to reach them can be marked given'); const b=ccRow(m); m.got='given';   // the one way found becomes given
    ccPut(c.id,'method_given',m.id,'Marked given: '+ccKind(m.kind,m.label)+' '+ccLbl(m.value),b,ccRow(m),[],null,by); return ccRow(m); }
  // (review) one Save, one call: the value, and main and opted out with it; needs_confirm changes nothing
  if(p.edit&&typeof p.edit==='object'&&!Array.isArray(p.edit)){ const e=p.edit, m=mine(e.id); if(!m) throw new Error('Not found');
    const on='opt_out' in e?ccBool(e,'opt_out'):null; if('opt_out' in e&&on==null) throw new Error('Say whether they opted out');
    const r=ccMethodEdit(c.id,m.id,e.value??m.value,'label' in e?e.label:m.label,!!(ccBool(e,'confirm')??ccBool(p,'confirm')),true); if(r.needs_confirm) return r;
    if(r.changed) ccPut(c.id,'method_edit',m.id,ccKind(r.before.kind,r.before.label)+': '+ccLbl(r.before.value)+' to '+ccLbl(r.after.value),r.before,r.after,r.copies,null,by);
    if(ccBool(e,'main')) ccMain(c,m,by); if(on!=null) ccOptOut(c,m,on,by);
    return Object.assign({},ccRow(m),{copied_to:r.places||[],changed:r.changed}); }
  if(p.main&&typeof p.main==='object'){ const m=mine(p.main.id); if(!m) throw new Error('Not found'); return ccMain(c,m,by); }
  if(p.opt_out&&typeof p.opt_out==='object'){ const o=p.opt_out, on=ccBool(o,'on'); if(on==null) throw new Error('Say whether they opted out'); const m=mine(o.id); if(!m) throw new Error('Not found'); return ccOptOut(c,m,on,by); }
  if(rm){ const m=mine(p.id); if(!m) throw new Error('Not found'); const r=ccMethodRemove(c.id,m.id,true);
    ccPut(c.id,'method_remove',m.id,'Removed '+ccKind(m.kind,m.label).toLowerCase()+' '+ccLbl(m.value),Object.assign({},r.before,{promoted:r.promoted}),{},r.copies,null,by); return {removed:m.id,copied_to:r.places}; }
  const fnd=CM().filter(x=>x.contact_id===c.id&&x.got==='found').map(x=>x.id), al=CM().filter(x=>x.contact_id===c.id).map(x=>x.id);
  // (review 2) an email new to them that is on someone else's record is refused, as an edit is (leadMethod itself unchanged)
  if(String(p.kind||'')==='email'){ const em=String(p.value||'').trim().toLowerCase(); if(!CM().some(x=>x.contact_id===c.id&&x.kind==='email'&&x.value_norm===em)) ccEmailOther(c.id,em); }
  const id=leadMethod(c.id,p.kind||'',p.value,p.label,p.got,p.where,/^\d{4}-\d{2}-\d{2}$/.test(String(p.on||''))?p.on:null); if(!id) throw new Error('Type it first');
  const m2=CM().find(x=>x.id===id); if(!al.includes(id)) ccPut(c.id,'method_add',id,'Added '+ccKind(m2.kind,m2.label).toLowerCase()+' '+ccLbl(m2.value),{},ccRow(m2),[],null,by);
  return Object.assign({},m2,{kept_found:fnd.includes(id)}); }
// agent_contact_owns: unchanged; each add (made or changed) and removal kept
function ccContactOwns(a,me){ const c=CT().find(x=>x.id===a.p_contact&&!x.archived_at); if(!c) throw new Error('Person not found'); const p=a.p||{}, by=me.email, cur0=ccBool(p,'current');   // (review) contact_bool
  if(ccBool(p,'remove')){ const x=CPL().find(y=>y.id===p.id&&y.contact_id===c.id); if(!x) throw new Error('Not found'); if(x.source!=='relab_tim') throw new Error('This link came from a property file or a lead, so it stays');
    const ob=ccOwn(x.id); DB.crm_property_links=CPL().filter(y=>y!==x); ccPut(c.id,'owns_remove',x.id,'No longer listed as owning: '+ccLbl(ccAddr(x.property_id)),ob,{},[],null,by); return {removed:x.id}; }
  if(leadAddr(p.address).length<3) throw new Error('Add the address'); const d=v=>/^\d{4}-\d{2}-\d{2}$/.test(String(v||''))?v:null, s=d(p.started_on), e=d(p.ended_on); if(s&&e&&e<s) throw new Error('The end comes before the start');
  const pid=leadPropertyFor(p.address).id; if(propRemoved(pid)) throw new Error('That address is a property file in Removed'); const cur=cur0!==false&&!e;
  let x=CPL().find(y=>y.contact_id===c.id&&y.property_id===pid&&y.role==='owner'); const ob=x?ccOwn(x.id):null; if(!x) CPL().push(x={id:uid(),contact_id:c.id,property_id:pid,role:'owner',source:'relab_tim',created_at:stamp()});
  if(x.source==='relab_tim') Object.assign(x,{is_current:cur,started_on:s,ended_on:cur?null:(e||now().slice(0,10)),notes:lTxt(p,'notes',1000)||null,updated_at:now()});
  const oa=ccOwn(x.id); if(!same(oa,ob||{})) ccPut(c.id,'owns_add',x.id,(ob?'What they own changed: ':'Owns: ')+ccLbl(ccAddr(pid)),ob||{},oa,[],null,by); return x; }
// agent_person_around: someone in People, or someone new matched as agent_lead_person matches (a doubt is refused with their id)
function ccPersonAround(a,me){ const c=CT().find(x=>x.id===a.p_contact); if(!c||c.archived_at) throw new Error('Person not found'); const p=a.p, by=me.email;
  if(!p||typeof p!=='object'||Array.isArray(p)) throw new Error('Nothing to save');
  const asWord=k=>(CC_AS[k]||k).toLowerCase(), anyway=!!ccBool(p,'new_anyway');
  if(ccBool(p,'remove')){ const rr=CRR().find(r=>r.id===p.id&&(r.from_contact_id===c.id||r.to_contact_id===c.id)); if(!rr) throw new Error('Not found');
    const o=CT().find(x=>x.id===(rr.from_contact_id===c.id?rr.to_contact_id:rr.from_contact_id)), b=ccRow(rr); DB.crm_relationships=CRR().filter(r=>r!==rr);
    ccPut(c.id,'around_remove',rr.id,'Taken off people around them: '+ccLbl(ccWho(o))+' ('+asWord(rr.relationship)+')',b,{},[],null,by); return {removed:rr.id}; }
  const as=String(p.as||''); if(!CC_AS[as]) throw new Error('Say who they are to them');
  const nm=lTxt(p,'name',200), em=lTxt(p,'email',200).toLowerCase(), mo=lTxt(p,'mobile',40); let cid, mb;
  if(String(p.contact_id||'')){ cid=p.contact_id; if(cid===c.id) throw new Error('That is the same person'); if(!CT().some(x=>x.id===cid&&!x.archived_at)) throw new Error('Person not found'); mb='record'; }
  else { if(!nm) throw new Error('Add their name'); if(joint(nm)) throw new Error("One person's name only"); if(em&&!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(em)) throw new Error('Check the email address');
    const f=personFind(nm,null,em,null,true,'tim'); if(!f) throw new Error('Add their name'); cid=f.id; mb=f.by;
    if(f.doubt){ const who=mb==='new'?(f.dc||cid):cid; throw ccErr("There's already someone like this: "+ccWho(CT().find(x=>x.id===who))+'. Choose them from People instead.','person:'+who); }   // nothing made (ccTx)
    if(cid===c.id) throw new Error('That is the same person');
    // (review) someone new with the very name of someone in People (not archived): asked, their ids in the detail ("people:<id>,<id>")
    if(mb==='new'&&!anyway){ const nn=t=>String(t||'').replace(/\s+/g,' ').trim().toLowerCase(), dups=CT().filter(k=>!k.archived_at&&k.id!==cid&&k.id!==c.id&&(nn(k.display_name)===nn(nm)||nn(k.legal_name)===nn(nm)))
        .sort((x,y)=>(x.created_at||'')<(y.created_at||'')?-1:(x.created_at||'')>(y.created_at||'')?1:(x.id<y.id?-1:1)).slice(0,5);
      if(dups.length) throw ccErr("There's already someone called "+ccWho(dups[0])+'. Choose them, or add a new person anyway.','people:'+dups.map(k=>k.id).join(',')); }   // nothing made (ccTx)
    if(mb==='new'){ const n=CT().find(x=>x.id===cid); n.relationship='lead'; n.temperature='dormant'; }
    if(em) leadMethod(cid,'email',em,null,'given',null,null); if(mo) leadMethod(cid,'phone',mo,null,'given',null,null); }
  if(CRR().some(r=>r.relationship===as&&((r.from_contact_id===c.id&&r.to_contact_id===cid)||(r.from_contact_id===cid&&r.to_contact_id===c.id)))) throw new Error('Already there');
  const rr={id:uid(),from_contact_id:c.id,to_contact_id:cid,relationship:as,notes:null,started_on:ccToday(),created_at:stamp()}; CRR().push(rr);
  ccPut(c.id,'around_add',rr.id,'Added to people around them: '+ccLbl(ccWho(CT().find(x=>x.id===cid)))+' ('+asWord(as)+')',{},ccRow(rr),[],null,by);
  return {id:rr.id,contact_id:cid,matched_by:mb}; }
// agent_person_change_undo: the newest change of its thing only, through the same checks; recorded copies put back where they still hold
function ccChangeUndo(a,me){ const ch=CCH().find(x=>x.id===a.p_change); if(!ch) throw new Error('Not found'); if(ch.undo_of) throw new Error("An undo can't be undone. Change it again instead.");   // (review)
  const c=CT().find(x=>x.id===ch.contact_id); if(!c||c.archived_at) throw new Error('Person not found');
  if(!ccOpen(ch.id)) throw new Error('This was changed again since. Undo the newer change first.');   // (review 3) other refusals say their own words
  const b=ch.before||{}, s0=ccState(c.id,ch.what,ch.target); let back=[];
  const grpOf=m=>y=>y.contact_id===c.id&&(y.kind===m.kind||(['mobile','phone'].includes(m.kind)&&['mobile','phone'].includes(y.kind)));
  if(ch.what==='names'){ back=ccCopiesBack(c.id,ch.copies); ccNamesApply(c.id,{first:b.first,last:b.last,preferred:b.preferred,legal:b.legal,firm:b.firm},false,b.display_name??'',true); }
  else if(ch.what==='temperature') c.temperature=b.temperature;
  else if(ch.what==='how_met') Object.assign(c,{how_met:b.how??null,met_on:b.on??null,how_met_note:b.note??null});
  else if(ch.what==='consent') Object.assign(c,{marketing_consent:b.state||'unknown',consent_source:b.how??null,consent_at:b.at??null});
  else if(ch.what==='notes') c.notes=b.notes??null;
  else if(ch.what==='want'){ const w=(DB.crm_profiles||[]).find(x=>x.id===ch.target&&x.contact_id===c.id&&!x.lead_id);
    if(w) Object.assign(w,{motivation:b.motivation??null,timeframe:b.timeframe??null,price_expectation:b.price_expectation??null,price_min:b.price_min??null,price_max:b.price_max??null,bedrooms_min:b.bedrooms_min??null,suburbs:Array.isArray(b.suburbs)?b.suburbs:[],criteria:b.criteria||{},notes:b.notes??null,updated_at:now()}); }
  else if(ch.what==='method_add') ccMethodRemove(c.id,ch.target,false);
  else if(ch.what==='method_remove'){ if(CM().some(y=>y.id===ch.target||(y.contact_id===c.id&&y.kind===b.kind&&y.value_norm===b.value_norm))) throw new Error('They already have this');
    if(b.kind==='email') ccEmailOther(c.id,b.value_norm);   // (review 2) refused as an edit is when someone else has it now
    const row=ccRow(b); delete row.promoted; CM().push(row);
    // (review) never two main ones: the one the removal made main gives it back when it is the only other main one; else this one is not main
    const others=CM().filter(y=>grpOf(row)(y)&&y.id!==row.id&&y.is_primary);
    if(row.is_primary&&others.length){ if(others.every(y=>y.id===b.promoted)) others.forEach(y=>{ y.is_primary=false; }); else row.is_primary=false; }
    back=ccCopiesBack(c.id,ch.copies); }
  else if(ch.what==='method_edit'){
    // (review) an email now on a property file row or open prelisting that this change didn't write there: refused
    const m=CM().find(x=>x.id===ch.target&&x.contact_id===c.id);
    if(m&&m.kind==='email'&&m.value_norm!==String(b.value||'').trim().toLowerCase()){ const si=ccSignin(c.id,m.value_norm), cp=ch.copies||[];
      if(si.pp.some(y=>!cp.some(e=>e.table==='property_people'&&e.field==='email'&&e.id===y))||si.pl.some(y=>!cp.some(e=>e.table==='prelistings'&&e.field==='contact_email'&&e.id===y)))
        throw new Error('This email is now used for their property pages. Change it there, or edit it here instead of undoing.'); }
    const r=ccMethodEdit(c.id,ch.target,b.value,b.label,!!a.p_confirm,false); if(r.needs_confirm) return r; back=ccCopiesBack(c.id,ch.copies); }
  else if(ch.what==='method_main'){ const m=CM().find(x=>x.id===ch.target), prev=b.was_main?CM().find(x=>x.id===b.was_main&&x.contact_id===c.id):null; CM().filter(grpOf(m)).forEach(y=>{ y.is_primary=prev?y.id===prev.id:(y.id===m.id?false:y.is_primary); }); }
  else if(ch.what==='method_opt_out'){ const m=CM().find(x=>x.id===ch.target&&x.contact_id===c.id); if(m) m.opted_out_at=b.opted_out_at??null; }
  else if(ch.what==='method_given'){ const m=CM().find(x=>x.id===ch.target&&x.contact_id===c.id); if(m) Object.assign(m,{got:b.got??null,found_where:b.found_where??null,found_on:b.found_on??null}); }
  else if(ch.what==='owns_add'){ const lk=CPL().find(x=>x.id===ch.target&&x.contact_id===c.id);
    if(!Object.keys(b).length){ if(!lk||lk.source!=='relab_tim') throw new Error('This link came from a property file or a lead, so it stays'); DB.crm_property_links=CPL().filter(x=>x!==lk); }
    else if(lk) Object.assign(lk,{is_current:b.is_current,started_on:b.started_on??null,ended_on:b.ended_on??null,notes:b.notes??null,updated_at:now()}); }
  else if(ch.what==='owns_remove'){ if(CPL().some(y=>y.id===ch.target||(y.contact_id===c.id&&y.property_id===b.property_id&&y.role===b.role))) throw new Error('They already have this'); if(propRemoved(b.property_id)) throw new Error('That address is a property file in Removed'); CPL().push(Object.assign(ccRow(b),{updated_at:now()})); }
  else if(ch.what==='around_add') DB.crm_relationships=CRR().filter(x=>x.id!==ch.target);
  else if(ch.what==='around_remove'){ const oth=[b.from_contact_id,b.to_contact_id].find(x=>x&&x!==c.id);   // (review 2) the other person archived since
    if(CT().some(x=>x.id===oth&&x.archived_at)) throw new Error("They're archived now. Bring them back from People's Archived fold first.");
    if(CRR().some(y=>y.id===ch.target||(y.relationship===b.relationship&&((y.from_contact_id===b.from_contact_id&&y.to_contact_id===b.to_contact_id)||(y.from_contact_id===b.to_contact_id&&y.to_contact_id===b.from_contact_id))))) throw new Error('Already there'); CRR().push(ccRow(b)); }
  const nid=ccPut(c.id,ch.what,ch.target,'Undid: '+ch.label,s0||{},ccState(c.id,ch.what,ch.target)||{},back,ch.id,me.email);
  return {ok:true,id:nid,copied_back:[...new Set(back.map(e=>e.address))]}; }
const nzDue=d=>new Date(Date.parse(d+'T09:00:00+13:00')).toISOString();   // 9am in Dunedin (summer time, as the tests run in December)
// ── 061: Several leads, one contact (mirrors migrations/061_several_leads.sql) ──
// lead_people: the people on a lead, each with a part, one connect_first (always leads.contact_id); each has its own person_links row
// (source 'lead_person'), which is how the First visit files them by their existing record. Tim reads it; only these functions write.
const LPP=()=>(DB.lead_people||=[]);
const LEAD_PARTS=['owner','co_owner','buyer','co_buyer','developer','neighbour','family','adviser','other'];
// the migration's backfill (one row per lead with a person), done before each lead call so a seeded lead behaves as on the database
function leadPeopleBackfill(){ LD().forEach(l=>{ if(l.contact_id&&!LPP().some(x=>x.lead_id===l.id&&x.contact_id===l.contact_id)) leadPeoplePut(l.id,l.contact_id,null,!LPP().some(x=>x.lead_id===l.id&&x.connect_first)); }); }
function leadPeoplePut(lid,cid,part,first){ const l=LD().find(x=>x.id===lid); if(!l) throw new Error('Lead not found'); if(part&&!LEAD_PARTS.includes(part)) throw new Error('Choose their part');
  if(first) LPP().filter(x=>x.lead_id===lid&&x.connect_first&&x.contact_id!==cid).forEach(x=>{ x.connect_first=false; x.updated_at=now(); });
  let r=LPP().find(x=>x.lead_id===lid&&x.contact_id===cid);
  if(!r) LPP().push(r={id:uid(),lead_id:lid,contact_id:cid,part:part||(l.kind==='seller'?'owner':'buyer'),connect_first:!!first,created_at:stamp(),updated_at:now()});
  else { if(part) r.part=part; r.connect_first=r.connect_first||!!first; r.updated_at=now(); }
  let k=PLK().find(x=>x.source==='lead_person'&&x.source_id===r.id); if(!k) PLK().push(k={id:uid(),source:'lead_person',source_id:r.id,role:null,matched_by:'record',doubt:null,doubt_contact_id:null,created_at:stamp()});
  k.contact_id=cid; k.property_id=l.property_id; k.updated_at=now(); return r.id; }
// (review F2) a possible match for a person just made: the same name as someone on record whatever the details, or a shared phone, mobile,
// email or message handle with someone of another name; the words say which
function leadPossibleSame(cid){ const me=CT().find(x=>x.id===cid); const nm=norm(ctName(me)); const mine=CM().filter(m=>m.contact_id===cid), grp=k=>['mobile','phone'].includes(k)?'number':k==='email'?'email':'message handle';
  let best=null;
  for(const c of CT().filter(c=>c.id!==cid&&!c.archived_at).sort((a,b)=>(a.created_at||'')<(b.created_at||'')?-1:1)){
    const same=!!nm&&[c.display_name,c.legal_name,c.preferred_name].some(x=>x&&norm(x)===nm), theirs=CM().filter(m=>m.contact_id===c.id);
    const sh=mine.find(a=>['mobile','phone','email','social'].includes(a.kind)&&a.value_norm&&theirs.some(b=>b.value_norm===a.value_norm&&grp(b.kind)===grp(a.kind))); const nm2=ctName(c);
    if(same&&sh) return {id:c.id,words:'Same name and the same '+grp(sh.kind)+' as '+nm2+', already on record. Check whether they are the same person.'};
    if(!best&&same) best={id:c.id,words:'Same name as '+nm2+', already on record. Check whether they are the same person.'};
    if(!best&&sh) best={id:c.id,words:'Same '+grp(sh.kind)+' as '+nm2+', already on record with a different name. Check whether they are the same person.'}; }
  return best; }
// one person goes lead to contact. (review F5) A goal is connected only when its person to connect with first is a contact
// (F5, re-review R2 and R4) a goal is connected exactly while its person to connect with first is a contact, dated from the day they
// became one (crm_contacts.contact_since, else the earliest goal they connected on, else now, then kept)
function leadStamp(lid){ const l=LD().find(x=>x.id===lid); if(!l) return; const c=CT().find(x=>x.id===l.contact_id);
  if(!c||ctRel(c)==='lead'){ l.connected_at=null; return; }
  if(!c.contact_since) c.contact_since=LD().filter(x=>x.contact_id===c.id&&x.connected_at).map(x=>x.connected_at).sort()[0]||now();
  l.connected_at=c.contact_since; }
function leadConnectPerson(cid){ const c=CT().find(x=>x.id===cid); if(c&&ctRel(c)==='lead'){ c.relationship='contact'; c.temperature='dormant'; c.contact_since=c.contact_since||now(); }
  let n=0; LD().filter(l=>l.status==='open'&&l.contact_id===cid).forEach(l=>{ leadStamp(l.id); l.updated_at=now(); n++; }); return n; }
const PRF2=()=>(DB.crm_profiles||=[]);
// "Same person" on a lead's doubt: the lead, its person, steps, touches and its own wants move to the person on record; (F3) the
// duplicate's owner link at the place ends unless another goal of theirs is there; (F1) when the duplicate is left with nothing, all
// Tim typed on it comes across and the archived record says who it was joined to
function leadPersonJoin(lid,dup,to){ if(!lid||!dup||!to||dup===to) return; const d=LPP().find(x=>x.lead_id===lid&&x.contact_id===dup), t=LPP().find(x=>x.lead_id===lid&&x.contact_id===to);
  if(d&&t){ DB.person_links=PLK().filter(x=>!(x.source==='lead_person'&&x.source_id===t.id)); DB.lead_people=LPP().filter(x=>x!==t); Object.assign(d,{contact_id:to,part:t.part,connect_first:d.connect_first||t.connect_first}); }
  else if(d) d.contact_id=to;
  PLK().filter(x=>((x.source==='lead_person'&&d&&x.source_id===d.id)||(x.source==='lead'&&x.source_id===lid))&&x.contact_id===dup).forEach(x=>{ x.contact_id=to; x.updated_at=now(); });
  const l=LD().find(x=>x.id===lid); if(l){ if(l.contact_id===dup) l.contact_id=to; if(l.told_by_contact_id===dup) l.told_by_contact_id=to; leadStamp(lid); }   // (R2) joined onto a contact: connected
  CTK().filter(x=>x.lead_id===lid&&x.contact_id===dup).forEach(x=>{ x.contact_id=to; });
  const moveTouch=x=>{ if(!CCL().some(y=>y.communication_id===x.communication_id&&y.contact_id===to&&(y.property_id||null)===(x.property_id||null)&&y.role===x.role)) x.contact_id=to; };
  CCL().filter(x=>x.lead_id===lid&&x.contact_id===dup).forEach(moveTouch);
  PRF2().filter(x=>x.lead_id===lid&&x.contact_id===dup).forEach(x=>{ x.contact_id=to; });
  if(l&&l.property_id&&CPL().some(o=>o.contact_id===dup&&o.property_id===l.property_id&&o.role==='owner'&&o.is_current&&o.source==='lead')){ ownerLinkLead(to,l.property_id);
    if(!LPP().some(x=>x.contact_id===dup&&(LD().find(o=>o.id===x.lead_id)||{}).property_id===l.property_id)) CPL().filter(x=>x.contact_id===dup&&x.property_id===l.property_id&&x.role==='owner'&&x.source==='lead').forEach(x=>{ x.is_current=false; x.ended_on=x.ended_on||now().slice(0,10); }); }
  if(PLK().some(x=>x.contact_id===dup)||(DB.aml_files||[]).some(x=>x.contact_id===dup)) return;
  const D=CT().find(c=>c.id===dup), T=CT().find(c=>c.id===to), dn=ctName(D)||'the other record';
  const dt=new Date().toLocaleDateString('en-NZ',{day:'numeric',month:'short',year:'numeric',timeZone:'Pacific/Auckland'}), money0=v=>'$'+Number(v).toLocaleString('en-NZ');
  // (re-review R1) never refused: a want with no free place is written into the kept person's notes, every filled field, and stays on the archived record
  for(const w of PRF2().filter(x=>x.contact_id===dup&&!x.lead_id)){ if(!PRF2().some(x=>x.contact_id===to&&!x.lead_id&&x.profile_type===w.profile_type)) w.contact_id=to;
    else if(!PRF2().some(x=>x.lead_id===lid)&&w.profile_type===((l||{}).kind==='seller'?'seller':'buyer')){ w.contact_id=to; w.lead_id=lid; }
    else { const nb=(w.criteria||{}).note||w.notes; const said=[w.motivation&&'motivation '+w.motivation, w.timeframe&&'timeframe '+w.timeframe, w.price_expectation!=null&&'price hopes '+money0(w.price_expectation), w.price_min!=null&&'price from '+money0(w.price_min), w.price_max!=null&&'price to '+money0(w.price_max), (w.suburbs||[]).length&&'areas '+w.suburbs.join(', '), w.bedrooms_min!=null&&'bedrooms at least '+w.bedrooms_min, nb&&'note '+nb].filter(Boolean).join('; ');
      if(said) T.notes=[T.notes||'','From the record joined on '+dt+', what they want as a '+w.profile_type+': '+said.replace(/[. ]+$/,'')+'.'].filter(Boolean).join('\n'); } }   // (T2) one line each, a dated label and a full stop
  CRR().filter(r=>r.from_contact_id===dup&&r.to_contact_id!==to&&!CRR().some(x=>x.from_contact_id===to&&x.to_contact_id===r.to_contact_id&&x.relationship===r.relationship)).forEach(r=>{ r.from_contact_id=to; });
  CRR().filter(r=>r.to_contact_id===dup&&r.from_contact_id!==to&&!CRR().some(x=>x.to_contact_id===to&&x.from_contact_id===r.from_contact_id&&x.relationship===r.relationship)).forEach(r=>{ r.to_contact_id=to; });
  if(D&&String(D.notes||'').trim()) T.notes=[T.notes||'', 'From the record joined on '+dt+', their notes: '+String(D.notes).trim().replace(/[. ]+$/,'')+'.'].filter(Boolean).join('\n');
  (DB.crm_contact_tags||[]).filter(x=>x.contact_id===dup).forEach(x=>{ if(!DB.crm_contact_tags.some(y=>y.contact_id===to&&y.tag_id===x.tag_id)) DB.crm_contact_tags.push({contact_id:to,tag_id:x.tag_id,created_at:now()}); });
  CPL().filter(x=>x.contact_id===dup&&x.source==='relab_tim').forEach(x=>{ if(!CPL().some(y=>y.contact_id===to&&y.property_id===x.property_id&&y.role===x.role)) CPL().push(Object.assign({},x,{id:uid(),contact_id:to})); });
  CCL().filter(x=>x.contact_id===dup).forEach(moveTouch); CTK().filter(x=>x.contact_id===dup).forEach(x=>{ x.contact_id=to; }); LD().filter(x=>x.told_by_contact_id===dup).forEach(x=>{ x.told_by_contact_id=to; });
  // 063: their photos and documents come across too (the records; where each file is kept never changes)
  PERSON_JOIN=true; try { (DB.property_documents||[]).filter(x=>x.contact_id===dup).forEach(x=>pdUpdate(x,{contact_id:to})); } finally { PERSON_JOIN=false; }
  D.custom=Object.assign({},D.custom||{},{joined_to:to}); }
const leadWantJson=lid=>{ const w=PRF2().find(x=>x.lead_id===lid); return w?{id:w.id,type:w.profile_type,motivation:w.motivation||null,timeframe:w.timeframe||null,price_expectation:w.price_expectation??null,price_min:w.price_min??null,price_max:w.price_max??null,suburbs:w.suburbs||[],bedrooms_min:w.bedrooms_min??null,note:(w.criteria||{}).note||w.notes||null}:null; };
const leadPeopleJson=lid=>LPP().filter(x=>x.lead_id===lid).sort((a,b)=>(b.connect_first-a.connect_first)||(a.created_at<b.created_at?-1:1)).map(x=>{ const c=CT().find(y=>y.id===x.contact_id)||{}; return {contact_id:x.contact_id,name:ctName(c),part:x.part,connect_first:x.connect_first,relationship:ctRel(c),archived:!!c.archived_at}; });
const leadDoubtsJson=lid=>{ const rows=LPP().filter(x=>x.lead_id===lid).map(x=>x.id); return PLK().filter(x=>x.doubt&&((x.source==='lead'&&x.source_id===lid)||(x.source==='lead_person'&&rows.includes(x.source_id)))).sort((a,b)=>(a.created_at||'')<(b.created_at||'')?-1:1).map(x=>({link_id:x.id,contact_id:x.contact_id,name:ctName(CT().find(c=>c.id===x.contact_id)),doubt:x.doubt,other_id:x.doubt_contact_id||null,other_name:x.doubt_contact_id?ctName(CT().find(c=>c.id===x.doubt_contact_id)):''})); };
const ownerLinkLead=(cid,pid)=>{ let x=CPL().find(y=>y.contact_id===cid&&y.property_id===pid&&y.role==='owner'); if(!x) CPL().push({id:uid(),contact_id:cid,property_id:pid,role:'owner',is_current:true,started_on:now().slice(0,10),ended_on:null,source:'lead',created_at:stamp(),updated_at:now()}); else if(x.source==='lead'){ x.is_current=true; x.ended_on=null; } };
function leadRpc(name,a,me){
  if(!me||!AGENTS.includes(me.email)) return bad('Agent only');
  try{
  leadPeopleBackfill();   // 061
  const L=id=>{ const l=LD().find(x=>x.id===id); if(!l) throw new Error('Lead not found'); return l; };
  const ownerLink=(cid,pid,src)=>{ let x=CPL().find(y=>y.contact_id===cid&&y.property_id===pid&&y.role==='owner'); if(!x) CPL().push(x={id:uid(),contact_id:cid,property_id:pid,role:'owner',is_current:true,started_on:now().slice(0,10),ended_on:null,notes:null,source:src,created_at:stamp(),updated_at:now()}); else if(x.source==='lead'){ x.is_current=true; x.ended_on=null; } return x; };   // a link a file ended stays ended
  if(name==='agent_lead_create'){ const p=a.p||{}, k=p.kind;
    // 060: the phone's key. The same key again is that lead, in the same shape plus already_saved, and nothing is made or changed
    const ck=String(p.client_key||'').trim()||null; if(ck&&!/^[A-Za-z0-9_-]{8,64}$/.test(ck)) return bad('That capture key is not right');
    if(ck){ const o=LD().find(x=>x.client_key===ck); if(o) return ok({id:o.id,property_id:o.property_id,matched:!!o.property_id,made:false,person:o.contact_id?{contact_id:o.contact_id,matched_by:'record',doubt:null,kept_found:false}:null,file:!!o.property_id&&!(PT().find(x=>x.id===o.property_id)||{}).profile_only,already_saved:true}); }
    // 061: "Add a goal" and "Start a lead": a goal for a person already on record, by their record (nothing retyped, no matching)
    let cid0=null; if(p.contact_id){ if(!CT().some(x=>x.id===p.contact_id&&!x.archived_at)) return bad('Person not found'); cid0=p.contact_id; }
    if(!['seller','buyer'].includes(k)) return bad('Choose seller or buyer');
    let pl=lTxt(p,'place',300); const ad=leadAddr(p.address);
    if(!cid0&&!pl&&!ad&&!p.property_id&&!lTxt(p,'notes',20000)&&!lTxt(p,'said',4000)&&!lTxt(p,'link',1000)&&!String(p.name||'').trim()&&!String(p.email||'').trim()&&!String(p.phone||'').trim()) return bad('Add a place, a name, a link or a line of notes');
    const link=lTxt(p,'link',1000); if(link&&!/^https?:\/\//i.test(link)) return bad('A link starts with https://');
    if(!cid0&&!pl&&!ad&&!p.property_id&&!String(p.social||'').trim()&&!lTxt(p,'notes',20000)&&!lTxt(p,'said',4000)&&!lTxt(p,'link',1000)&&!String(p.name||'').trim()&&!String(p.email||'').trim()&&!String(p.phone||'').trim()) return bad('Add a place, a name, a link or a line of notes');
    let pid=null, made=false, matched=false;
    if(k==='seller'){ if(p.property_id){ if(!PT().some(x=>x.id===p.property_id)) return bad('Property not found'); if(propRemoved(p.property_id)) return bad('This property file is in Removed. Bring it back first'); pid=p.property_id; matched=true; }
      else { // the same matching as the later save: exact is that record; written another way, refused until chosen or "different"
        if(ad.length>=3&&!p.different&&!PT().some(x=>leadAddr(x.address).toLowerCase()===ad.toLowerCase())){ const o=PT().filter(x=>x.address&&window.APPR&&APPR.addrMatch(x.address,ad)==='same').sort((x,y)=>(x.created_at||'')<(y.created_at||'')?-1:1)[0]; if(o) return bad(`That address looks like one on record as "${o.address}". Choose it, or say it is a different property`); }
        const f=leadPropertyFor(ad); pid=f.id; made=f.made; matched=!f.made; }
      if(!pl) pl=(PT().find(x=>x.id===pid)||{}).address||ad; }
    else if(ad&&!pl) pl=ad.slice(0,300);
    const l={id:uid(),kind:k,status:'open',place:pl.slice(0,300),property_id:pid,contact_id:null,came_from:lTxt(p,'came_from',200),link,told_by:lTxt(p,'told_by',200),told_by_contact_id:null,said:lTxt(p,'said',4000),notes:lTxt(p,'notes',20000),connected_at:null,lockedon_added_at:null,became_file_at:null,closed_at:null,closed_reason:null,closed_note:'',created_at:stamp(),updated_at:now(),created_by:me.email,client_key:ck};
    LD().push(l); let person=null;
    if(pid&&!(PT().find(x=>x.id===pid)||{}).profile_only) l.became_file_at=now();   // Leads holds only what has no file yet
    if(cid0){ person=leadRpcSync('agent_lead_person',{p_id:l.id,p:{as:'main',contact_id:cid0}},me).data; }   // 061
    else if(String(p.name||'').trim()||String(p.email||'').trim()||String(p.phone||'').trim()||String(p.social||'').trim()){ const r=leadRpcSync('agent_lead_person',{p_id:l.id,p:{as:'main',name:p.name,email:p.email,email_got:p.email_got||'given',email_where:p.email_where,phone:p.phone,phone_got:p.phone_got||'given',phone_where:p.phone_where,social:p.social,social_label:p.social_label,social_got:p.social_got||p.email_got||'given',social_where:p.social_where||p.email_where}},me);
      // 060: a refusal here undoes the whole save, as the database's one transaction does (the lead, and a place made for it)
      if(r.error){ DB.leads=LD().filter(x=>x!==l); if(made) DB.properties=PT().filter(x=>x.id!==pid); return bad(r.error); } person=r.data; }
    // 061: a new person who may be someone already on record (agent_lead_person checks it): the doubt waits on this lead for Tim's tap
    if(person&&person.doubt){ const k=PLK().find(x=>x.source==='lead'&&x.source_id===l.id); person=Object.assign({},person,{doubt_contact:k?k.doubt_contact_id:null}); }
    save(); return ok({id:l.id,property_id:pid,matched,made,person,file:!!pid&&!(PT().find(x=>x.id===pid)||{}).profile_only}); }
  if(name==='agent_lead_person'){ const r=leadRpcSync(name,a,me); return r.error?bad(r.error):(save(),ok(r.data)); }
  if(name==='agent_lead_save'){ const l=L(a.p_id), p=a.p||{};
    ['place','came_from','link','told_by','said','notes'].forEach(k=>{ if(k in p) l[k]=lTxt(p,k,{place:300,came_from:200,link:1000,told_by:200,said:4000,notes:20000}[k]); });
    if('link' in p&&l.link&&!/^https?:\/\//i.test(l.link)) return bad('A link starts with https://');
    if('address' in p){ if(!l.property_id) return bad('A buyer lead has no property address'); const pr=PT().find(x=>x.id===l.property_id); if(!pr.profile_only) return bad('This property is a file now. Change its address on the property file');
      const ad=leadAddr(p.address); if(ad&&ad.length<3) return bad('Add the address'); if(ad.length>300) return bad('That address is too long');
      const o=ad&&PT().find(x=>x.id!==pr.id&&x.address&&(leadAddr(x.address).toLowerCase()===ad.toLowerCase()||(window.APPR&&APPR.addrMatch(x.address,ad)==='same')));
      if(o&&o.profile_only) return bad(`That address is already on record as "${o.address}", a place that is not a property file. Use that record, so the place keeps one record`);   // 061
      if(o) return bad(`That address is already on record as "${o.address}". Close this lead and capture it again from that address, so the place keeps one record`);
      const k0=slPropKey(pr.address), k1=slPropKey(ad); pr.address=ad; pr.updated_at=now(); if(!l.place) l.place=ad.slice(0,300);
      if(k0&&k1&&k0!==k1) PNT().filter(n=>n.lead_id===l.id&&n.prop_key===k0).forEach(n=>{ n.prop_key=k1; n.updated_at=now(); }); }   // notes from this lead move with it
    l.updated_at=now(); save(); return ok(l); }
  // 072: each runs as one transaction (ccTx); every change is kept in crm_contact_changes
  if(name==='agent_contact_save') return ccTx(()=>ccContactSave(a,me));
  if(name==='agent_contact_method') return ccTx(()=>ccContactMethod(a,me));
  if(name==='agent_contact_owns') return ccTx(()=>ccContactOwns(a,me));
  if(name==='agent_person_around') return ccTx(()=>ccPersonAround(a,me));
  if(name==='agent_person_change_undo') return ccTx(()=>ccChangeUndo(a,me));
  // (review) agent_person_pick: up to 20 people in People of every kind, not archived, by part of any of their names; starting with it first
  if(name==='agent_person_pick'){ const t=String(a.p_q||'').replace(/[\u0000-\u001F\u007F]/g,' ').replace(/\s+/g,' ').trim().toLowerCase().slice(0,100); if(!t) return ok([]);
    return ok(CT().filter(k=>!k.archived_at&&[k.display_name,k.legal_name,k.preferred_name].some(x=>String(x||'').toLowerCase().includes(t)))
      .map(k=>({id:k.id,name:ccWho(k),legal_name:k.legal_name||null,preferred_name:k.preferred_name||null,relationship:ctRel(k)}))
      .sort((x,y)=>((!x.name.toLowerCase().startsWith(t))-(!y.name.toLowerCase().startsWith(t)))||(x.name.toLowerCase()<y.name.toLowerCase()?-1:x.name.toLowerCase()>y.name.toLowerCase()?1:(x.id<y.id?-1:1))).slice(0,20)); }
  if(name==='agent_lead_touch'){ const l0=L(a.p_id), p=a.p||{}, ch=p.channel;
    // 061: with whom: one of this goal's people (by default the person to connect with first)
    if(p.contact_id&&p.contact_id!==l0.contact_id&&!LPP().some(x=>x.lead_id===l0.id&&x.contact_id===p.contact_id)) return bad('That person is not on this goal');
    const l=Object.assign({},l0,{contact_id:p.contact_id||l0.contact_id}); if(!['call','letter','door_knock','direct_message','sighting','meeting','email','sms','note','other'].includes(ch)) return bad('Choose how');
    if(!l.contact_id&&!l.property_id) return bad('Add the person first, then log the touch');
    // 100: a touch is a diary entry, kept by the same function
    let q; try{ q={client_key:dyUuid(p.client_key)||crypto.randomUUID(),channel:ch,direction:p.direction,words:dyWords(p.summary,2000),source:'lead',
      tags:[{kind:'lead',id:l.id},{kind:'person',id:l.contact_id},{kind:'property',id:l.property_id}].filter(t=>t.id)}; }catch(e){ return bad(e.message); }
    if(/^\d{4}-\d{2}-\d{2}$/.test(p.at||'')) q.on=p.at; else if(p.at){ if(isNaN(Date.parse(p.at))) return bad('Check the date'); q.at=new Date(p.at).toISOString(); }
    return Promise.resolve(diaryRpc('agent_diary_add',{p:q})).then(r=>r.error?r:ok(CCM().find(m=>m.id===r.data.id))); }
  if(name==='agent_lead_step'){ const l=L(a.p_id), p=a.p||{}, ti=lTxt(p,'title',200); let t=CTK().find(x=>x.lead_id===l.id&&!x.done_at), t0=null;
    if(p.done){ if(!t) return bad('There is no next step to tick off'); t.done_at=now(); t.updated_at=now(); t0=t; t=null; }
    if(ti){ if(!/^\d{4}-\d{2}-\d{2}$/.test(String(p.due_on||''))) return bad('Choose the day'); const due=nzDue(p.due_on);
      // 069 (third review) report_trail_mine: new words on a trail step make it Tim's own step (source 'lead'); the same words keep it the trail's
      if(t){ const nw=x=>String(x||'').trim().replace(/\s+/g,' ').toLowerCase(); if(/^report_trail:/.test(t.source||'')&&nw(ti)!==nw(t.title)) t.source='lead'; Object.assign(t,{title:ti,due_at:due,updated_at:now()}); } else CTK().push({id:uid(),title:ti,due_at:due,done_at:null,contact_id:l.contact_id,property_id:l.property_id,source:'lead',lead_id:l.id,created_at:stamp(),updated_at:now()}); }
    if(t0) reportTrailNext(l,t0);   // 069: the trail's next step, as the deferred trigger makes it when the tap ends
    save(); return ok(CTK().filter(x=>x.lead_id===l.id).sort((x,y)=>x.created_at<y.created_at?1:-1)); }
  if(name==='agent_lead_close'){ if(!['sold_other','not_selling','no_reply','other'].includes(a.p_reason)) return bad('Choose why'); const l=LD().find(x=>x.id===a.p_id&&x.status==='open'); if(!l) return bad('Lead not found, or already closed');
    Object.assign(l,{status:'closed',closed_at:now(),closed_reason:a.p_reason,closed_note:String(a.p_note||'').trim(),updated_at:now()}); save(); return ok(l); }
  if(name==='agent_lead_reopen'){ if(LD().some(x=>x.id===a.p_id&&x.closed_reason==='joined')) return bad('This goal was joined to another one, so it stays closed');   // 097
    const ar=LPP().filter(x=>x.lead_id===a.p_id).sort((x,y)=>y.connect_first-x.connect_first).map(x=>CT().find(c=>c.id===x.contact_id)).find(c=>c&&c.archived_at);
    if(ar) return bad('Bring '+(ctName(ar)||'this person')+' back from Archived first');   // 061 (review F6)
    const l=LD().find(x=>x.id===a.p_id&&x.status==='closed'); if(!l) return bad('Lead not found, or not closed'); Object.assign(l,{status:'open',closed_at:null,closed_reason:null,closed_note:'',updated_at:now()}); leadStamp(l.id); save(); return ok(l); }   // 061 (T1): connected again if its connect-first person is a contact
  if(name==='agent_lead_connect'){ const l=L(a.p_id); if(!l.contact_id) return bad('Add the person you connected with first'); l.connected_at=l.connected_at||now(); l.updated_at=now();
    leadConnectPerson(l.contact_id); save(); return ok(l); }   // 061: only the person to connect with first; the lead's other people stay as they are
  if(name==='agent_lead_want'){ const l=L(a.p_id), p=a.p||{}; if(!l.contact_id) return bad('Add the person first'); const t=l.kind==='seller'?'seller':'buyer';
    let r=PRF2().find(x=>x.lead_id===l.id); if(!r) PRF2().push(r={id:uid(),contact_id:l.contact_id,profile_type:t,status:'active',source:'lead',lead_id:l.id,created_at:now()});
    const num=(v,re)=>re.test(String(v??''))?+v:null, subs=(Array.isArray(p.suburbs)?p.suburbs:[]).map(x=>String(x).trim()).filter(Boolean);
    Object.assign(r,{profile_type:t,property_id:null,motivation:t==='seller'?(lTxt(p,'motivation',1000)||null):null,timeframe:t==='seller'?(lTxt(p,'timeframe',200)||null):null,price_expectation:t==='seller'?num(p.price_expectation,/^[0-9]{1,9}$/):null,
      price_min:t==='buyer'?num(p.price_min,/^[0-9]{1,9}$/):null,price_max:t==='buyer'?num(p.price_max,/^[0-9]{1,9}$/):null,bedrooms_min:t==='buyer'?num(p.bedrooms_min,/^[0-9]{1,2}$/):null,suburbs:t==='buyer'?subs:[],criteria:t==='buyer'?{note:lTxt(p,'note',2000)}:{},notes:t==='seller'?(lTxt(p,'note',2000)||null):null,updated_at:now()});
    save(); return ok(leadWantJson(l.id)); }
  if(name==='agent_person_connect'){ const c=CT().find(x=>x.id===a.p_contact&&!x.archived_at); if(!c) return bad('Person not found'); const n=leadConnectPerson(c.id); save(); return ok({contact_id:c.id,relationship:ctRel(c),temperature:ctTemp(c),goals:n}); }
  if(name==='agent_lead_people_add'){ const l=L(a.p_id), p=a.p||{}; if(!LEAD_PARTS.includes(p.part)) return bad('Choose their part');
    const nm=lTxt(p,'name',200), em=lTxt(p,'email',200).toLowerCase(), ph=lTxt(p,'phone',40), so=lTxt(p,'social',300); let cid, mb, dbt=null, dc=null;
    if(p.contact_id){ if(!CT().some(x=>x.id===p.contact_id&&!x.archived_at)) return bad('Person not found'); cid=p.contact_id; mb='record'; }
    else { if(!nm&&!em&&!ph&&!so) return bad('Add a name, an email, a number or where to message them'); if(em&&!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(em)) return bad('Check the email address');
      if(!nm&&!em){ const c={id:uid(),kind:'person',display_name:'',legal_name:null,preferred_name:null,lead_source:'lead',marketing_consent:'unknown',status:'active',aml_status:'none',relationship:'lead',temperature:'dormant',created_at:stamp(),updated_at:now()}; CT().push(c); cid=c.id; mb='new'; }
      else { const f=personFind(nm,null,em,l.property_id,true,'lead'); cid=f.id; mb=f.by; dbt=f.doubt||null; dc=f.dc||null; if(mb==='new'){ const c=CT().find(x=>x.id===cid); c.relationship='lead'; c.temperature='dormant'; if(!nm) c.display_name=''; } } }
    const fnd=CM().filter(x=>x.contact_id===cid&&x.got==='found').map(x=>x.id); let kf=false;
    if(em) kf=fnd.includes(leadMethod(cid,'email',em,null,p.email_got||'given',p.email_where,null))||kf;
    if(ph) kf=fnd.includes(leadMethod(cid,'phone',ph,null,p.phone_got||'given',p.phone_where,null))||kf;
    if(so) kf=fnd.includes(leadMethod(cid,'social',so,p.social_label,p.social_got||'given',p.social_where,null))||kf;
    if(mb==='new'&&!dbt){ const q=leadPossibleSame(cid); if(q){ dc=q.id; dbt=q.words; } }
    const first=!l.contact_id||!!p.connect_first; const rid=leadPeoplePut(l.id,cid,p.part,false);
    if(dbt){ const k=PLK().find(x=>x.source==='lead_person'&&x.source_id===rid); Object.assign(k,{doubt:dbt,doubt_contact_id:dc,matched_by:mb}); }
    if(['owner','co_owner'].includes(p.part)&&l.property_id) ownerLinkLead(cid,l.property_id);
    if(first) leadRpc('agent_lead_people_set',{p_id:l.id,p_contact:cid,p:{connect_first:true}},me);
    l.updated_at=now(); save(); return ok({contact_id:cid,matched_by:mb,doubt:dbt,doubt_contact:dc,kept_found:kf,connect_first:first}); }
  if(name==='agent_lead_people_set'){ const l=L(a.p_id), p=a.p||{}; const r=LPP().find(x=>x.lead_id===l.id&&x.contact_id===a.p_contact); if(!r) return bad('That person is not on this goal');
    if(p.remove){ if(r.connect_first) return bad('Mark someone else to connect with first, then take this person off'); if(!LPP().some(x=>x.lead_id===l.id&&x!==r)) return bad('They are the only person on this goal');
      DB.person_links=PLK().filter(x=>!(x.source==='lead_person'&&x.source_id===r.id)); DB.lead_people=LPP().filter(x=>x!==r);
      if(l.property_id&&!LPP().some(x=>x.contact_id===a.p_contact&&LD().some(o=>o.id===x.lead_id&&o.property_id===l.property_id&&o.status==='open'))) CPL().filter(x=>x.contact_id===a.p_contact&&x.property_id===l.property_id&&x.role==='owner'&&x.source==='lead').forEach(x=>{ x.is_current=false; x.ended_on=x.ended_on||now().slice(0,10); });
      save(); return ok({removed:a.p_contact}); }
    if('part' in p){ if(!LEAD_PARTS.includes(p.part)) return bad('Choose their part'); r.part=p.part; r.updated_at=now(); if(['owner','co_owner'].includes(p.part)&&l.property_id) ownerLinkLead(a.p_contact,l.property_id); }
    if(p.connect_first&&!r.connect_first){ if(PLK().some(x=>x.source==='lead'&&x.source_id===l.id&&x.doubt)) return bad('Answer "Same person?" on this goal first');
      leadPeoplePut(l.id,a.p_contact,null,true); l.contact_id=a.p_contact; l.updated_at=now();
      leadStamp(l.id);   // (F5, R2, R4) connected exactly while connect first is a contact, from the day they became one
      let k=PLK().find(x=>x.source==='lead'&&x.source_id===l.id); if(!k) PLK().push(k={id:uid(),source:'lead',source_id:l.id,created_at:stamp()});
      Object.assign(k,{contact_id:a.p_contact,property_id:l.property_id,role:l.property_id&&['owner','co_owner'].includes(r.part)?'owner':null,matched_by:'record',doubt:null,doubt_contact_id:null,updated_at:now()}); }
    save(); return ok(r); }
  if(name==='agent_lead_use_record'){ const l=L(a.p_id); if(!l.property_id) return bad('A buyer lead has no property address'); const old=PT().find(x=>x.id===l.property_id); if(!old.profile_only) return bad('This property is a file now. Change its address on the property file');
    const tg=PT().find(x=>x.id===a.p_property); if(!tg||tg.id===old.id) return bad('That record is not there now'); if(!tg.profile_only) return bad('That address is a property file. Close this lead and capture it again from that address, so the place keeps one record');
    const ad=leadAddr(a.p_address); if(ad.length<3||!(leadAddr(tg.address).toLowerCase()===ad.toLowerCase()||(window.APPR&&APPR.addrMatch(tg.address,ad)==='same'))) return bad('That record is for another address');
    if((DB.property_documents||[]).some(d=>d.property_id===old.id)) return bad("This lead's place has its own photos or documents, so it keeps its own record. Close this lead and capture it again from that address");
    if(FV().some(f=>f.property_id===old.id)) return bad("This lead's place has its own profile, so it keeps its own record. Close this lead and capture it again from that address");
    if(LD().some(o=>o.property_id===old.id&&o.id!==l.id)) return bad('Another lead shares this place, so it keeps its own record');
    if(!l.place||l.place===old.address) l.place=String(tg.address).slice(0,300); l.property_id=tg.id; l.updated_at=now();
    const rows=LPP().filter(x=>x.lead_id===l.id).map(x=>x.id); PLK().filter(x=>x.property_id===old.id&&((x.source==='lead'&&x.source_id===l.id)||(x.source==='lead_person'&&rows.includes(x.source_id)))).forEach(x=>{ x.property_id=tg.id; });
    CPL().filter(o=>o.property_id===old.id&&o.role==='owner'&&o.is_current&&o.source==='lead').forEach(o=>ownerLinkLead(o.contact_id,tg.id)); CPL().filter(o=>o.property_id===old.id&&o.source==='lead').forEach(o=>{ o.is_current=false; o.ended_on=o.ended_on||now().slice(0,10); });
    CTK().filter(x=>x.lead_id===l.id&&x.property_id===old.id).forEach(x=>{ x.property_id=tg.id; }); CCL().filter(x=>x.lead_id===l.id&&x.property_id===old.id).forEach(x=>{ x.property_id=tg.id; });
    const k0=slPropKey(old.address), k1=slPropKey(tg.address); if(k0&&k1&&k0!==k1) PNT().filter(n=>n.lead_id===l.id&&n.prop_key===k0).forEach(n=>{ n.prop_key=k1; n.updated_at=now(); });
    if(old.address&&!CPL().some(x=>x.property_id===old.id&&x.is_current)) old.address='';
    save(); return ok(l); }
  if(name==='agent_person_archive'){ const c=CT().find(x=>x.id===a.p_contact); if(!c) return bad('Person not found'); if(c.archived_at) return bad('Already archived');
    const src=(PLK().filter(x=>x.contact_id===c.id&&!['lead','lead_person'].includes(x.source)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?-1:1)[0]||{}).source;
    if(src) return bad({property_people:'They are on a property file, so they stay',agreement_people:'They are on an agreement, so they stay',offer_signer:'They are on an offer, so they stay',prelisting:'They are on a Questions before we meet, so they stay',lawyer_link:'They are a lawyer on a file, so they stay'}[src]||'They are on The Quiet List, so they stay');
    if(PP().some(x=>x.contact_id===c.id)||CPL().some(x=>x.contact_id===c.id&&x.is_current&&!(PT().find(y=>y.id===x.property_id)||{}).profile_only)) return bad('They are on a property file, so they stay');
    if((DB.aml_files||[]).some(x=>x.contact_id===c.id)) return bad('They have an AML file, so they stay');
    if(LD().some(l=>l.status==='open'&&!l.became_file_at&&(l.contact_id===c.id||LPP().some(x=>x.lead_id===l.id&&x.contact_id===c.id)))) return bad('They have an open goal. Close it first');
    if(LD().some(l=>l.status==='open'&&l.told_by_contact_id===c.id)) return bad('They told you about an open lead, so they stay');
    Object.assign(c,{archived_at:now(),status:'archived',archived_by:me.email,updated_at:now()}); save(); return ok({id:c.id,archived_at:c.archived_at}); }
  if(name==='agent_person_restore'){ const c=CT().find(x=>x.id===a.p_contact); if(!c) return bad('Person not found'); if(!c.archived_at) return bad('They are not archived'); if(!c.archived_by) return bad('This record was joined to another person, so it stays archived');
    Object.assign(c,{archived_at:null,archived_by:null,status:c.status==='archived'?'active':c.status,updated_at:now()}); save(); return ok({id:c.id,archived_at:null}); }
  if(name==='agent_people_archived') return ok(CT().filter(c=>c.archived_at&&c.archived_by).sort((x,y)=>x.archived_at<y.archived_at?1:-1).map(c=>({id:c.id,name:ctName(c),relationship:ctRel(c),archived_at:c.archived_at})));
  if(name==='agent_lead_lockedon'){ const l=L(a.p_id); l.lockedon_added_at=a.p_on?(l.lockedon_added_at||now()):null; l.updated_at=now(); save(); return ok(l); }
  if(name==='agent_lead_council'){ const l=L(a.p_id); if(!l.property_id) return bad('Lead not found'); const pr=PT().find(x=>x.id===l.property_id); if(!pr.profile_only) return ok({recorded:0,file:true});
    const lk=CL().find(x=>x.id===a.p_lookup); if(!lk) return bad('Lookup not found'); if(lk.property_id&&lk.property_id!==pr.id) return bad('That lookup is for another property'); if(lk.status!=='ok') return ok({recorded:0});
    if(Date.now()-Date.parse(lk.created_at)>=DAY30) return bad('That lookup is more than 30 days old. Look again first'); if(!lookFits(pr.address,lk)) return bad('That lookup is for another address');
    let n=0; ((lk.result||{}).values||[]).forEach(it=>{ const k=it.key; if(!/^[a-z0-9_]{1,60}$/.test(String(k||''))||!['string','number'].includes(typeof it.value)||!String(it.value).trim()) return; const pk=k==='land_area'?'pLand':k; let v=it.value;
      if(pk==='pLand'){ if(!/^[0-9]+(\.[0-9]+)?$/.test(String(v).trim())) return; v=Math.round(+v); }
      profileRecord(pr.id,pk,v,'council',null,it.as_of_label||it.as_of||String(it.fetched_at||'').slice(0,10),it.source_name,it.display,me.email,'never'); n++; });   // beside, never chosen for him
    if(!lk.property_id) lk.property_id=pr.id; save(); return ok({recorded:n}); }
  if(name==='agent_lead_note'){ const l=L(a.p_id), b=String(a.p_body||''); if(!b.trim()) return bad('Write the note first'); if(b.length>4000) return bad('That note is too long');
    const lp=PT().find(x=>x.id===l.property_id); if(lp&&!lp.profile_only) return bad('This place is a property file now. Add notes on the property file');
    const k=slPropKey((lp||{}).address); if(!k) return bad("Add the street address first. Until then, keep notes in the lead's own notes");
    const n={id:uid(),prop_key:k,body:b.trim(),audience:'private',created_by:me.email,created_at:stamp(),updated_at:now(),removed_at:null,lead_id:l.id}; PNT().push(n); save(); return ok({id:n.id,body:n.body,created_at:n.created_at}); }
  if(name==='agent_leads') return ok(LD().slice().sort((x,y)=>x.created_at<y.created_at?1:-1).map(l=>{ const p=PT().find(x=>x.id===l.property_id), c=CT().find(x=>x.id===l.contact_id), t=CTK().find(x=>x.lead_id===l.id&&!x.done_at);
    return {id:l.id,kind:l.kind,status:l.status,place:l.place,property_id:l.property_id,address:p?p.address:null,profile_only:p?!!p.profile_only:null,contact_id:l.contact_id,name:c?ctName(c):null,connected_at:l.connected_at,lockedon_added_at:l.lockedon_added_at,became_file_at:l.became_file_at,closed_at:l.closed_at,closed_reason:l.closed_reason,created_at:l.created_at,updated_at:l.updated_at,step:t?{id:t.id,title:t.title,due_at:t.due_at}:null,
      relationship:c?ctRel(c):null,people:leadPeopleJson(l.id),doubts:leadDoubtsJson(l.id),card_doc_id:l.card_doc_id&&leadCardFits(l,l.card_doc_id)?l.card_doc_id:null,came_from:l.came_from||''}; }));   // 061; 063: card_doc_id while the pick still fits (lead_card_doc); 068: came_from
  // 068 agent_report_signups: the Dunedin Sales Report sign-ups behind a lead (report_signups, written only by the sales-report door), oldest first
  if(name==='agent_report_signups') return ok((DB.report_signups||[]).filter(s=>s.lead_id===a.p_lead).sort((x,y)=>x.created_at<y.created_at?-1:1).map(s=>({id:s.id,first_name:s.first_name,last_name:s.last_name,email:s.email,mobile:s.mobile,mainly:s.mainly||null,
    wants_update:!!s.wants_update,consent:!!s.consent,consent_at:s.consent_at||null,consent_words:s.consent_words||null,via:s.via,way_in:s.way_in||'report',tag:s.tag||'',created_at:s.created_at,opened_at:s.opened_at||null,last_opened_at:s.last_opened_at||null,open_count:s.open_count||0,
    suburbs_viewed:s.suburbs_viewed||[],address:s.address||'',own_home:s.own_home||null,own_away:s.own_away||null,timing:s.timing||null,call_asked_at:s.call_asked_at||null,call_mailed_at:s.call_mailed_at||null,call_mail_error:s.call_mail_error||null,
    dismissed_at:s.dismissed_at||null,email_asked_at:s.email_proven_at?null:(s.email_asked_at||null),   // 078: asked for the full report by email, not opened yet
    // 069: Relab's finds and Tim's tick, and Lives in
    relab_state:s.relab_state||null,relab_finds:s.relab_finds||[],relab_looked_at:s.relab_looked_at||null,relab_pick:s.relab_pick??null,relab_ticked_at:s.relab_ticked_at||null,lives:reportLivesIn(s),
    // 071 (mirrors migrations/071_sales_texts.sql): the sold-near-me request (report_texts, one a sign-up) and its 5 newest texts (text_log), newest first
    // (second review) two kinds a sign-up: the sold request (kind 'sold', the default here) and the call's mobile (kind 'call', under call); the 5 newest texts of both
    texts:(()=>{ const rs=(DB.report_texts||[]).filter(x=>x.signup_id===s.id), t=rs.find(x=>(x.kind||'sold')==='sold')||{}, c=rs.find(x=>x.kind==='call'); if(!t.id&&!c) return null;
      return {suburb:t.suburb||null,suburbs:t.suburbs||(t.suburb?[t.suburb]:null),status:t.status||null,mobile:t.mobile||null,asked_at:t.asked_at||null,checked_at:t.checked_at||null,stopped_at:t.stopped_at||null,stop_how:t.stop_how||null,consent_at:t.consent_at||null,consent_words:t.consent_words||null,
        number_stopped:t.id?textStopped(t.mobile_e164):null,   // 071 (review)
        stop_mark:t.status==='stopped'?textStopMark(t.mobile_e164,t.stopped_at):null,   // 078: the stop shown, for "Turn texts back on"
        last_stop_at:t.status==='stopped'?textLastStop(t.mobile_e164,t.stopped_at):null,   // 078: and when they last asked
        texts_on:(()=>{ const os=Array.isArray(DB.offer_settings)?DB.offer_settings[0]:DB.offer_settings; return !!(os&&os.texts_on); })(),   // 071 (third review): the off switch (offer_settings.texts_on, default off)
        // 071 (fourth review) report_texts_held: the replies read last were starved, or texting is on and no clean read of the replies in 2 hours (or none yet)
        held:(()=>{ const os=(Array.isArray(DB.offer_settings)?DB.offer_settings[0]:DB.offer_settings)||{}; return !!os.texts_replies_starved_at
          || (!!os.texts_on && (!os.texts_replies_clean_at || Date.now()-new Date(os.texts_replies_clean_at).getTime() > 2*3600e3)); })(),
        call:c?{mobile:c.mobile,status:c.status,asked_at:c.asked_at||null,checked_at:c.checked_at||null,stopped_at:c.stopped_at||null,stop_how:c.stop_how||null,number_stopped:textStopped(c.mobile_e164),call_words:c.call_words||null,call_words_at:c.call_words_at||null}:null,
        sent:(DB.text_log||[]).filter(g=>g.ref_kind==='report_texts'&&(g.ref_id===t.id||(c&&g.ref_id===c.id))).sort((x,y)=>x.created_at<y.created_at?1:-1).slice(0,5).map(g=>({at:g.created_at,status:g.status,purpose:g.purpose,body:g.body,error:g.error||null}))}; })()})));
  // 071 (review) agent_report_text_stop: Tim's "Stop texts to this number" (text_stop_number: a 'stop' note once, every request with the number stopped)
  // (second review) every number of the sign-up: its sold request's and its call's
  if(name==='agent_report_text_stop'){ const ts=(DB.report_texts||[]).filter(x=>x.signup_id===a.p_signup); if(!ts.length) return bad('No texts for them to stop');
    const nums=[...new Set(ts.map(t=>t.mobile_e164))].filter(v=>!textStopped(v)); if(!nums.length) return ok({ok:true,again:true,stopped:0});
    let n=0; nums.forEach(v=>{ (DB.text_log||=[]).push({id:uid(),to_norm:v,body:'Tim stopped texts to this number on the lead ('+me.email+')',purpose:'stop',status:'note',ref_kind:null,ref_id:null,error:null,created_at:now()});
      (DB.report_texts||[]).forEach(x=>{ if(x.mobile_e164===v&&x.status!=='stopped'){ x.status='stopped'; x.stopped_at=now(); x.stop_how='tim'; x.pending_to=null; n++; } }); });
    save(); return ok({ok:true,stopped:n}); }
  // 078 agent_report_text_start: Tim's "Turn texts back on": the sold request with a checked number, a 'stop_lifted' note just after the stop it lifts, nothing sent.
  // Only the stop his page was showing (p_stop, the stop_mark above); going: false while texting is off or held
  if(name==='agent_report_text_start'){ const t=(DB.report_texts||[]).find(x=>x.signup_id===a.p_signup&&(x.kind||'sold')==='sold');
    if(!t||!t.checked_at) return bad('Their number was never checked, so there are no texts to turn back on');
    const os=(Array.isArray(DB.offer_settings)?DB.offer_settings[0]:DB.offer_settings)||{}, going=!!os.texts_on&&!os.texts_replies_starved_at&&!!os.texts_replies_clean_at&&Date.now()-Date.parse(os.texts_replies_clean_at)<=2*3600e3;
    if(t.status!=='stopped') return ok({ok:true,again:true,going});
    if(!a.p_stop) return bad('This page is out of date. Reload it, then try again.');
    if(a.p_stop!==textStopMark(t.mobile_e164,t.stopped_at)) return bad("They've stopped again since you opened this. Reload the page to see it.");
    const last=Math.max(Date.parse(t.stopped_at),...(DB.text_log||[]).filter(g=>g.to_norm===t.mobile_e164&&g.status==='note'&&g.purpose==='stop').map(g=>Date.parse(g.created_at)));
    (DB.text_log||=[]).push({id:uid(),to_norm:t.mobile_e164,body:'Tim turned texts back on for this number on the lead at '+new Date().toLocaleString('en-NZ',{timeZone:'Pacific/Auckland'})+', as they asked him to ('+me.email+')',purpose:'stop_lifted',status:'note',ref_kind:null,ref_id:null,error:null,created_at:new Date(last+1).toISOString()});
    t.status='checked'; t.stopped_at=null; t.stop_how=null; t.seen_to=now(); t.pending_to=null; save(); return ok({ok:true,going}); }
  // 069 (mirrors migrations/069_report_follow_up.sql): Waiting to open, Relab once per person, Lives in, where people look from
  const RSU=()=>(DB.report_signups||=[]);
  if(name==='agent_report_waiting') return ok(RSU().filter(s=>!s.opened_at&&Date.parse(s.last_sent_at||s.created_at)>=Date.now()-30*864e5).sort((x,y)=>x.created_at<y.created_at?1:-1)
    .map(s=>({id:s.id,first_name:s.first_name,last_name:s.last_name,created_at:s.created_at,last_sent_at:s.last_sent_at||null,via:s.via,way_in:s.way_in||'report',tag:s.tag||'',goes_at:new Date(Date.parse(s.last_sent_at||s.created_at)+30*864e5).toISOString(),
      // 078: no first text of theirs has gone, and why (owed, refused, gave_up, stopped)
      first_text:s.email?null:(()=>{ const t=(DB.report_texts||[]).find(x=>x.signup_id===s.id&&x.kind==='sold')||{}, g=(DB.text_log||[]).filter(x=>x.ref_kind==='report_texts'&&x.ref_id===t.id&&x.purpose==='report_first'), n=g.filter(x=>x.status==='failed'&&!/^Not sent:/.test(x.error||'')).length;
        return g.some(x=>x.status!=='failed')?null:textStopped(t.mobile_e164)||(DB.report_texts||[]).some(x=>x.kind==='sold'&&x.mobile_e164===t.mobile_e164&&x.status==='stopped'&&x.checked_at)?'stopped':n>=3?'gave_up':n?'refused':'owed'; })()})));
  if(name==='agent_report_relab_waiting') return ok(RSU().filter(s=>!s.relab_state&&s.opened_at&&!s.dismissed_at&&LD().some(l=>l.id===s.lead_id&&l.status==='open'&&!l.became_file_at))
    .sort((x,y)=>x.opened_at<y.opened_at?-1:1).slice(0,20).map(s=>({id:s.id,first_name:s.first_name,last_name:s.last_name,address:s.address||'',suburb:reportAddrSuburb(s.address),looked_at:s.suburbs_viewed||[]})));
  if(name==='agent_report_relab_fill'){ const f=a.p_finds; if(!Array.isArray(f)) return bad('The finds must be a list (an empty list for none found)'); if(f.length>5) return bad('At most 5 homes: if more owners have this name, send the 5 that fit best');
    const y0=new Date().getFullYear(), o=[];
    for(const x of f){ if(!x||typeof x!=='object'||Object.keys(x).some(k=>!['address','suburb','since'].includes(k))) return bad('Each home is {address, suburb, since}');
      const ad=String(x.address||'').replace(/\s+/g,' ').trim(), sb=rsSub(String(x.suburb||'').replace(/\s+/g,' ').trim());
      if(ad.length<5||ad.length>200||!/[0-9]/.test(ad)||!/[a-z]{2}/i.test(ad)||/[<>"\\{}]/.test(ad)) return bad("A home's address can't be read: "+ad.slice(0,60));
      if(sb.length>60||(sb&&!/^[a-z][a-z .'-]*$/i.test(sb))) return bad("A home's suburb can't be read");
      if(x.since!=null&&!(/^[0-9]{4}$/.test(String(x.since))&&+x.since>=1900&&+x.since<=y0)) return bad("The year owned since can't be read");
      o.push({address:ad,suburb:sb,since:x.since==null?null:+x.since}); }
    const s=RSU().find(x=>x.id===a.p_signup); if(!s) return bad("That sign-up isn't there any more"); if(!s.lead_id) return bad("That sign-up hasn't been opened, so it isn't looked up");
    if(s.relab_state) return ok({ok:true,already:true,state:s.relab_state});
    Object.assign(s,{relab_state:o.length?'found':'none',relab_finds:o,relab_looked_at:now(),updated_at:now()}); save(); return ok({ok:true,state:s.relab_state,n:o.length}); }
  if(name==='agent_report_relab_tick'){ const ch=a.p_choice; if(!Number.isInteger(ch)||ch<-1||ch>4) return bad('Choose one of the homes, or None of these');
    const s=RSU().find(x=>x.id===a.p_signup); if(!s) return bad("That sign-up isn't there any more"); if(!s.relab_state) return bad("Relab hasn't been looked at for them yet");
    if(s.relab_pick!=null){ if(s.relab_pick===ch) return ok({ok:true,again:true,lives:reportLivesIn(s)}); return bad('You have already ticked for them'); }
    const fs=s.relab_finds||[]; if(ch>=fs.length) return bad("That home isn't one of Relab's finds for them");
    Object.assign(s,{relab_pick:ch,relab_ticked_at:now(),updated_at:now()}); let linked=false, note=null;
    const l=LD().find(x=>x.id===s.lead_id), ad=ch>=0?[fs[ch].address,fs[ch].suburb].filter(Boolean).join(', '):null;
    const pre='Relab, '+new Date().toLocaleDateString('en-NZ',{day:'numeric',month:'short',year:'numeric',timeZone:'Pacific/Auckland'})+': ';
    if(ad&&!s.address&&l){ const onl=!!s.contact_id&&LPP().some(x=>x.lead_id===l.id&&x.contact_id===s.contact_id);
      if(l.kind!=='buyer'||l.property_id||l.status!=='open'||l.connected_at||!onl) note=pre+'you ticked '+ad+' as their home. It was not linked to them, because '+(!onl?'they are no longer one of the people on this lead':l.status!=='open'?'this lead is closed':l.connected_at?'you have connected with them, so the lead is yours to shape':'this lead already has a place')+'.';
      else { const r=leadPropertyFor(ad), pr=PT().find(x=>x.id===r.id);
        if(r.made&&pr&&pr.profile_only){ Object.assign(l,{kind:'seller',property_id:r.id,place:l.place||ad.slice(0,300),updated_at:now()});
          PLK().filter(x=>x.source==='lead'&&x.source_id===l.id).forEach(x=>{ x.property_id=r.id; if(x.contact_id===s.contact_id) x.role='owner'; });
          const rows=LPP().filter(x=>x.lead_id===l.id); PLK().filter(x=>x.source==='lead_person'&&rows.some(y=>y.id===x.source_id)).forEach(x=>{ x.property_id=r.id; });
          rows.filter(x=>x.contact_id===s.contact_id).forEach(x=>{ x.part='owner'; }); ownerLinkLead(s.contact_id,r.id);
          CTK().filter(x=>x.lead_id===l.id&&!x.done_at).forEach(x=>{ x.property_id=r.id; }); note=pre+'you ticked '+ad+' as their home, so they are its owner on this lead.'; linked=true; }
        else note=pre+'you ticked '+ad+' as their home. It is already on your leads, so this lead was not joined to it.'; } }
    if(note&&l) l.notes=[l.notes||'',note].filter(Boolean).join('\n');
    save(); return ok({ok:true,linked,lives:reportLivesIn(s)}); }
  if(name==='agent_report_follow'){ const lib=reportSuburbLib(); return ok(RSU().filter(s=>s.lead_id).sort((x,y)=>x.created_at<y.created_at?-1:1).map(s=>({id:s.id,lead_id:s.lead_id,first_name:s.first_name,lives:reportLivesIn(s,lib),looked_at:s.suburbs_viewed||[],open_count:s.open_count||0}))); }
  if(name==='agent_report_moves'){ const m=new Map(), lib=reportSuburbLib();
    RSU().filter(s=>s.opened_at&&Date.parse(s.created_at)>=Date.now()-90*864e5).forEach(s=>{ const fr=reportLivesIn(s,lib).suburb||'Unknown';
      (s.suburbs_viewed||[]).forEach(tt=>{ const k=fr+'|'+tt; if(!m.has(k)) m.set(k,{from:fr,to:tt,n:0,who:[]}); const e=m.get(k); e.n++; e.who.push({lead_id:s.lead_id,name:s.first_name+' '+s.last_name}); }); });
    return ok([...m.values()].sort((x,y)=>y.n-x.n||(x.from<y.from?-1:x.from>y.from?1:x.to<y.to?-1:1)).slice(0,30)); }
  // 063 agent_lead_card: the picture Tim picked for a goal's card (empty clears it): a photo or post screenshot with a preview, not
  // removed, on a seller goal's place, or with one of the people on a buyer goal
  if(name==='agent_lead_card'){ const l=L(a.p_id);
    if(!a.p_doc){ l.card_doc_id=null; save(); return ok({id:l.id,card_doc_id:null}); }
    const d=PD().find(x=>x.id===a.p_doc); if(!d||d.archived_at) return bad('Picture not found');
    if(!d.thumb_path||!['Photo','Post or listing screenshot'].includes(d.kind)) return bad('Choose a photo or a screenshot');
    if(!((l.kind==='seller'&&d.property_id&&d.property_id===l.property_id)||(l.kind==='buyer'&&d.contact_id&&(d.contact_id===l.contact_id||LPP().some(x=>x.lead_id===l.id&&x.contact_id===d.contact_id))))) return bad('That picture is not on this goal');
    l.card_doc_id=d.id; save(); return ok({id:l.id,card_doc_id:d.id}); }
  if(name==='agent_lead_get'){ const l=L(a.p_id), p=PT().find(x=>x.id===l.property_id), k=p?slPropKey(p.address):null;
    return ok(Object.assign({},l,{card_doc_id:l.card_doc_id||null,property:p?{id:p.id,address:p.address,profile_only:!!p.profile_only,stage:p.stage,title_ref:p.title_ref,found:p.found||{},description:p.description||{}}:null,person:l.contact_id?leadPersonJson(l.contact_id):null,
      told_by_person:l.told_by_contact_id?{id:l.told_by_contact_id,name:ctName(CT().find(x=>x.id===l.told_by_contact_id))}:null,
      owners:l.property_id?CPL().filter(x=>x.property_id===l.property_id&&x.role==='owner'&&x.is_current&&x.contact_id!==l.contact_id).map(x=>Object.assign(leadPersonJson(x.contact_id)||{},{link_id:x.id})):[],
      around:CRR().filter(r=>r.from_contact_id===l.contact_id&&!(CT().find(x=>x.id===r.to_contact_id)||{}).archived_at).map(r=>Object.assign(leadPersonJson(r.to_contact_id)||{},{relationship_id:r.id,as:r.relationship})),
      // 061: this goal's own touches and every touch with any of its people (logged once on a person, shown on all their goals)
      touches:(()=>{ const ppl=LPP().filter(x=>x.lead_id===l.id).map(x=>x.contact_id).concat(l.contact_id?[l.contact_id]:[]); return CCM().filter(m=>CCL().some(x=>x.communication_id===m.id&&(x.lead_id===l.id||ppl.includes(x.contact_id)))).sort((x,y)=>x.occurred_at<y.occurred_at?1:-1)
        .map(m=>{ const ls=CCL().filter(x=>x.communication_id===m.id); const c1=ls.filter(x=>x.contact_id).sort((x,y)=>(y.lead_id===l.id)-(x.lead_id===l.id))[0]; return {id:m.id,channel:m.channel,direction:m.direction,occurred_at:m.occurred_at,summary:m.summary,contact_id:c1?c1.contact_id:null,lead_id:(ls.find(x=>x.lead_id)||{}).lead_id||null}; }); })(),
      people:LPP().filter(x=>x.lead_id===l.id).sort((a,b)=>(b.connect_first-a.connect_first)||(a.created_at<b.created_at?-1:1)).map(x=>Object.assign(leadPersonJson(x.contact_id)||{},{part:x.part,connect_first:x.connect_first,row_id:x.id})),
      doubts:leadDoubtsJson(l.id), want:leadWantJson(l.id),
      steps:CTK().filter(t=>t.lead_id===l.id).sort((x,y)=>(!x.done_at?-1:!y.done_at?1:x.done_at<y.done_at?1:-1)).map(t=>({id:t.id,title:t.title,due_at:t.due_at,done_at:t.done_at})),
      place_notes:k?PNT().filter(n=>n.prop_key===k&&!n.removed_at).sort((x,y)=>x.created_at<y.created_at?1:-1).map(n=>({id:n.id,body:n.body,created_at:n.created_at})):[],note_key:k})); }
  if(name==='agent_person_get'){ const c=CT().find(x=>x.id===a.p_contact); if(!c) return bad('Person not found');
    return ok(Object.assign(leadPersonJson(c.id),{archived:!!c.archived_at,
      around:CRR().filter(r=>(r.from_contact_id===c.id||r.to_contact_id===c.id)&&!(CT().find(x=>x.id===(r.from_contact_id===c.id?r.to_contact_id:r.from_contact_id))||{}).archived_at).map(r=>{ const o=CT().find(x=>x.id===(r.from_contact_id===c.id?r.to_contact_id:r.from_contact_id))||{}; return {id:r.id,as:r.relationship,other_id:o.id,other_name:o.display_name,from_me:r.from_contact_id===c.id}; }),
      owns:CPL().filter(x=>x.contact_id===c.id&&x.role==='owner'&&!propRemoved(x.property_id)).sort((x,y)=>(y.is_current-x.is_current)||(x.created_at<y.created_at?-1:1)).map(x=>{ const p=PT().find(y=>y.id===x.property_id)||{}; const ld=LD().filter(l=>l.property_id===p.id).sort((m,n)=>m.created_at<n.created_at?1:-1)[0];
        const gl=LD().filter(l=>l.property_id===p.id&&l.status==='open'&&LPP().some(q=>q.lead_id===l.id&&q.contact_id===c.id)).sort((m,n)=>m.created_at<n.created_at?1:-1)[0];
        return {id:x.id,property_id:x.property_id,address:p.address,profile_only:!!p.profile_only,role:x.role,is_current:x.is_current,started_on:x.started_on||null,ended_on:x.ended_on||null,notes:x.notes||null,source:x.source,created_at:x.created_at,removed:false,lead_id:ld?ld.id:null,goal_id:gl?gl.id:null}; }),
      wants:(DB.crm_profiles||[]).filter(w=>w.contact_id===c.id&&(w.status||'active')==='active'&&!w.lead_id).map(w=>({id:w.id,type:w.profile_type,motivation:w.motivation,timeframe:w.timeframe,price_expectation:w.price_expectation,price_min:w.price_min,price_max:w.price_max,suburbs:w.suburbs||[],bedrooms_min:w.bedrooms_min,note:(w.criteria||{}).note||w.notes||null,source:w.source})),
      touches:CCM().filter(m=>CCL().some(x=>x.communication_id===m.id&&x.contact_id===c.id)).sort((x,y)=>x.occurred_at<y.occurred_at?1:-1).map(m=>({id:m.id,channel:m.channel,direction:m.direction,occurred_at:m.occurred_at,summary:m.summary})),
      leads:LD().filter(l=>l.contact_id===c.id||l.told_by_contact_id===c.id).map(l=>({id:l.id,kind:l.kind,place:l.place,status:l.status,connected_at:l.connected_at,became_file_at:l.became_file_at,property_id:l.property_id})),
      // 061: their goals (every lead they are on, open first), with the place, next step, state, their part and the others on it
      goals:LPP().filter(x=>x.contact_id===c.id).map(x=>({x,l:LD().find(l=>l.id===x.lead_id)})).filter(g=>g.l).sort((a,b)=>((b.l.status==='open'&&!b.l.became_file_at)-(a.l.status==='open'&&!a.l.became_file_at))||(a.l.created_at<b.l.created_at?-1:1)).map(({x,l})=>{ const t=CTK().find(y=>y.lead_id===l.id&&!y.done_at), pr=PT().find(y=>y.id===l.property_id);
        return {id:l.id,kind:l.kind,place:l.place,status:l.status,property_id:l.property_id,address:pr?pr.address:null,connected_at:l.connected_at,became_file_at:l.became_file_at,closed_reason:l.closed_reason,part:x.part,connect_first:x.connect_first,created_at:l.created_at,
          step:t?{id:t.id,title:t.title,due_at:t.due_at}:null,want:leadWantJson(l.id),others:leadPeopleJson(l.id).filter(o=>o.contact_id!==c.id).map(o=>({contact_id:o.contact_id,name:o.name,part:o.part,connect_first:o.connect_first}))}; }),
      archived_by_you:!!c.archived_by,
      joined_to:(c.custom||{}).joined_to?(()=>{ const j=CT().find(x=>x.id===c.custom.joined_to); return j?{id:j.id,name:ctName(j)}:null; })():null,
      // 072: what they typed on the sales report (it stays on their report), and every change kept, newest first, with Undo where it can be
      typed_name:(()=>{ const s=(DB.report_signups||[]).filter(x=>x.contact_id===c.id).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?1:-1)[0]; return s&&s.first_name!=null&&s.last_name!=null?((s.first_name+' '+s.last_name).trim()||null):null; })(),
      changes:CCH().filter(x=>x.contact_id===c.id).sort((x,y)=>x.at<y.at?1:-1).slice(0,50).map(x=>({id:x.id,at:x.at,by:x.by,what:x.what,label:x.label,undo_of:x.undo_of,undone:CCH().some(u=>u.undo_of===x.id),can_undo:ccCanUndo(x.id)})),
      changes_total:CCH().filter(x=>x.contact_id===c.id).length})); }
  // People adds only people who came through a lead and are now contacts (P4 brings the rest)
  if(name==='agent_people') return ok(CT().filter(c=>!c.archived_at&&ctRel(c)!=='lead'&&(c.lead_source==='lead'||LD().some(l=>l.contact_id===c.id)||CPL().some(x=>x.contact_id===c.id&&x.source==='lead'))&&!(PLK().some(x=>x.contact_id===c.id)&&!PLK().some(x=>x.contact_id===c.id&&(!x.property_id||!propRemoved(x.property_id)))))
    .sort((x,y)=>ctName(x).toLowerCase()<ctName(y).toLowerCase()?-1:1).map(c=>({id:c.id,name:ctName(c),legal_name:c.legal_name||null,preferred_name:c.preferred_name||null,relationship:ctRel(c),temperature:ctTemp(c)})));
  if(name==='agent_lead_people_for'){ const ids=[]; LD().filter(l=>l.property_id===a.p_property&&l.status==='open').forEach(l=>CPL().filter(x=>x.property_id===l.property_id&&x.role==='owner'&&x.is_current&&x.source==='lead').forEach(x=>{ if(!ids.some(y=>y.c===x.contact_id)) ids.push({c:x.contact_id,l:l.id}); }));
    // 061: every person on the open leads here, with their part
    LD().filter(l=>l.property_id===a.p_property&&l.status==='open').forEach(l=>LPP().filter(x=>x.lead_id===l.id).forEach(x=>{ const y=ids.find(z=>z.c===x.contact_id); if(!y) ids.push({c:x.contact_id,l:l.id,part:x.part}); else if(!y.part) y.part=x.part; }));
    return ok(ids.map(({c,l,part})=>{ const ct=CT().find(x=>x.id===c); if(!ct||ct.archived_at) return null; const ms=CM().filter(m=>m.contact_id===c).sort((x,y)=>(y.is_primary-x.is_primary)||(x.created_at<y.created_at?-1:1));
      const em=ms.find(m=>m.kind==='email'&&m.got!=='found'&&!m.opted_out_at), ph=ms.find(m=>['mobile','phone'].includes(m.kind)); return {contact_id:c,name:ctName(ct),email:em?em.value:null,phone:ph?ph.value:null,lead_id:l,part:part||null}; }).filter(Boolean)); }
  // (060: agent_lead_met is dropped; a call to it is an unknown function, as on the database)
  return bad('unknown rpc '+name);
  }catch(e){ return e.details?Promise.resolve({data:null,error:{message:e.message,details:e.details}}):bad(e.message); } }   // 072: a refusal's detail, as PostgREST sends it
// agent_lead_person, as a plain call (agent_lead_create calls it inside its own work)
function leadRpcSync(name,a,me){ try{
  const l=LD().find(x=>x.id===a.p_id); if(!l) return {error:'Lead not found'}; const p=a.p||{}, as=p.as||'';
  if(!['main','owner','told_by','partner','family','referred_by','lawyer','neighbour','friend','other'].includes(as)) return {error:'Say who this person is'};
  if(as==='owner'&&!l.property_id) return {error:'A buyer lead has no property to own'};
  const nm=lTxt(p,'name',200), em=lTxt(p,'email',200).toLowerCase(), ph=lTxt(p,'phone',40), so=lTxt(p,'social',300); let cid, mb, dbt=null;
  if(p.contact_id){ if(!CT().some(x=>x.id===p.contact_id&&!x.archived_at)) return {error:'Person not found'}; cid=p.contact_id; mb='record'; }
  else { if(!nm&&!em&&!ph&&!so) return {error:'Add a name, an email, a number or where to message them'}; if(em&&!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(em)) return {error:'Check the email address'};
    if(!nm&&!em){ const c={id:uid(),kind:'person',display_name:'',legal_name:null,preferred_name:null,lead_source:'lead',marketing_consent:'unknown',status:'active',aml_status:'none',relationship:'lead',temperature:'dormant',created_at:stamp(),updated_at:now()}; CT().push(c); cid=c.id; mb='new'; }   // "Name not known", never named after the number
    else { const f=personFind(nm,null,em,l.property_id,true,'lead'); if(!f) return {error:'Add a name or an email'}; cid=f.id; mb=f.by; dbt=f.doubt||null; var dcx=f.dc||null;
      if(mb==='new'){ const c=CT().find(x=>x.id===cid); c.relationship='lead'; c.temperature='dormant'; if(!nm) c.display_name=''; } } }
  const fnd=CM().filter(x=>x.contact_id===cid&&x.got==='found').map(x=>x.id); let kf=false;
  if(em) kf=fnd.includes(leadMethod(cid,'email',em,null,p.email_got||'given',p.email_where,null))||kf;
  if(ph) kf=fnd.includes(leadMethod(cid,'phone',ph,null,p.phone_got||'given',p.phone_where,null))||kf;
  if(so) kf=fnd.includes(leadMethod(cid,'social',so,p.social_label,p.social_got||'given',p.social_where,null))||kf;
  // 061 (review F2): a new person made as the one to connect with or another owner may be someone already on record
  if(mb==='new'&&!dbt&&['main','owner'].includes(as)){ const q=leadPossibleSame(cid); if(q){ dbt=q.words; var dcx=q.id; } }
  const owner=p.owner!==false;
  // "the person to connect with instead": the first person's owner link from this lead ends
  if(as==='main'&&l.contact_id&&l.contact_id!==cid&&l.property_id) CPL().filter(x=>x.contact_id===l.contact_id&&x.property_id===l.property_id&&x.role==='owner'&&x.source==='lead').forEach(x=>{ x.is_current=false; x.ended_on=x.ended_on||now().slice(0,10); });
  // 061: the person to connect with instead comes off this lead's people; the new one is on it, connect first. Another owner is on it too.
  if(as==='main'&&l.contact_id&&l.contact_id!==cid){ const old=LPP().filter(x=>x.lead_id===l.id&&x.contact_id===l.contact_id).map(x=>x.id); DB.person_links=PLK().filter(x=>!(x.source==='lead_person'&&old.includes(x.source_id))); DB.lead_people=LPP().filter(x=>!old.includes(x.id)); }
  if(as==='main') leadPeoplePut(l.id,cid,null,true);
  if(as==='owner'){ const rid=leadPeoplePut(l.id,cid,'co_owner',false); if(dbt){ const k=PLK().find(x=>x.source==='lead_person'&&x.source_id===rid); Object.assign(k,{doubt:dbt,doubt_contact_id:typeof dcx!=='undefined'?dcx:null,matched_by:mb}); } }
  if(as==='main'){ l.contact_id=cid; leadStamp(l.id); let k=PLK().find(x=>x.source==='lead'&&x.source_id===l.id); if(!k) PLK().push(k={id:uid(),source:'lead',source_id:l.id,created_at:now()}); Object.assign(k,{contact_id:cid,property_id:l.property_id,role:l.property_id&&owner?'owner':null,matched_by:mb,doubt:dbt,doubt_contact_id:dbt?(typeof dcx!=='undefined'?dcx:null):null,resolved_at:null,updated_at:now()}); }
  if((as==='main'&&l.property_id&&owner)||as==='owner'){ let x=CPL().find(y=>y.contact_id===cid&&y.property_id===l.property_id&&y.role==='owner'); if(!x) CPL().push({id:uid(),contact_id:cid,property_id:l.property_id,role:'owner',is_current:true,started_on:now().slice(0,10),ended_on:null,source:'lead',created_at:stamp(),updated_at:now()}); else if(x.source==='lead'){ x.is_current=true; x.ended_on=null; } }   // never revive a link a file ended
  if(as==='told_by') l.told_by_contact_id=cid;
  if(!['main','owner','told_by'].includes(as)){ const of=p.of_contact||l.contact_id; if(!of) return {error:'Add the person to connect with first'}; if(of===cid) return {error:'That is the same person'};
    if(!CRR().some(r=>r.from_contact_id===of&&r.to_contact_id===cid&&r.relationship===as)) CRR().push({id:uid(),from_contact_id:of,to_contact_id:cid,relationship:as,notes:lTxt(p,'note',500)||null,started_on:now().slice(0,10),created_at:stamp()}); }
  l.updated_at=now(); return {data:{contact_id:cid,matched_by:mb,doubt:dbt,kept_found:kf}};
  }catch(e){ return {error:e.message}; } }
// ── 100: the Diary (mirrors migrations/100_diary.sql, section 5, with its refusals word for word) ──
// An entry IS a crm_communications row, its tags crm_communication_links rows. Only these functions write; a kept row never changes. The
// four diary tables are Tim's to read. basis stands for the database's md5 of the words, the answers given and the corrections.
// localStorage: mockDiaryBusy = n: the next n adds answer "Busy, try again". diaryAi = 'off' | 'fail' | 'nothing' | 'changed'; diaryQuestions
// = the questions; diaryAccount = {body, gaps, flags}; diaryAiDelay = ms.
const DIARY_RPCS=['agent_diary_add','agent_diary_get','agent_diary_list','agent_diary_tags','agent_diary_answer','agent_diary_personal','agent_diary_account_edit','agent_diary_account_approve','agent_diary_steps','agent_diary_step_done'];
const DAN=()=>(DB.diary_answers||=[]), DAC=()=>(DB.diary_accounts||=[]), DPE=()=>(DB.diary_personal||=[]), DTC=()=>(DB.diary_tag_changes||=[]);
const dyUuid=x=>UUIDX.test(String(x||''))?String(x).toLowerCase():null, nzDate=t=>new Date(t).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
function dyWords(t,n){ const v=String(t==null?'':t).replace(/\r\n?/g,'\n').replace(/[\x01-\x08\x0b\x0c\x0e-\x1f\x7f]/g,''); if(v.replace(/^[ \n\t]+|[ \n\t]+$/g,'')==='') return ''; if(Array.from(v).length>n) throw new Error('That is too long ('+n+' characters at most)'); return v; }
const dyName=c=>[c.display_name,c.legal_name,c.preferred_name].map(x=>String(x||'').trim()).find(Boolean)||'Someone';
function dyTags(eid){ const k=CCL().filter(x=>x.communication_id===eid), of=f=>[...new Set(k.map(x=>x[f]).filter(Boolean))], out=[];
  of('contact_id').forEach(i=>{ const c=CT().find(x=>x.id===i); if(c) out.push({o:1,kind:'person',id:i,label:dyName(c),removed:!!c.archived_at}); });
  of('property_id').forEach(i=>{ const p=PT().find(x=>x.id===i); if(p) out.push({o:2,kind:'property',id:i,label:String(p.address||'').trim()||'A place with no address now',removed:propRemoved(i)}); });
  of('lead_id').forEach(i=>{ const l=LD().find(x=>x.id===i); if(l) out.push({o:3,kind:'lead',id:i,label:String(l.place||'').trim()||(l.kind==='seller'?'Seller lead':'Buyer lead'),removed:false}); });
  of('offer_id').forEach(i=>{ const f=(DB.property_offers||[]).find(x=>x.id===i); if(f) out.push({o:4,kind:'offer',id:i,label:'Offer, '+new Date(f.received_at).toLocaleDateString('en-NZ',{day:'numeric',month:'short',year:'numeric',timeZone:'Pacific/Auckland'}),removed:false}); });
  k.forEach(x=>Object.entries(x.gone||{}).forEach(([g,v])=>{ if(g==='person'||!out.some(o=>o.o===5&&o.kind===g&&o.label===v)) out.push({o:5,kind:g,id:null,label:v,removed:true}); }));
  return out.sort((a,b)=>a.o-b.o||(a.label<b.label?-1:a.label>b.label?1:0)||((a.id||'')<(b.id||'')?-1:1)).map(({o,...t})=>t); }
const dyHash=s=>[1,2,3,4].map(n=>{ let h=2166136261^(n*16777619); for(let i=0;i<s.length;i++) h=Math.imul(h^s.charCodeAt(i),16777619); return (h>>>0).toString(16).padStart(8,'0'); }).join('');   // 32 characters, like an md5
const dyBasis=eid=>{ const cor=CCM().filter(m=>m.corrects===eid).map(m=>m.id).sort(); return dyHash(JSON.stringify([(CCM().find(m=>m.id===eid)||{}).summary||'',DAN().filter(a=>(a.communication_id===eid||cor.includes(a.communication_id))&&a.answer!=='').map(a=>a.id).sort(),cor])); };
// what was sent, less the phone's clock and the names beside the tags (the database's diary_print)
const dySort=v=>Array.isArray(v)?v.map(dySort):v&&typeof v==='object'?Object.keys(v).sort().reduce((o,k)=>(o[k]=dySort(v[k]),o),{}):v;
const dyPrint=p=>{ const q=JSON.parse(JSON.stringify(p||{})); delete q.sent_at; delete q.phone_at; if(String(q.at_clock)==='true') delete q.at;
  q.tags=Array.isArray(q.tags)?q.tags.map(t=>({kind:t.kind,id:t.id})).sort((a,b)=>(a.kind+a.id)<(b.kind+b.id)?-1:1):null; return JSON.stringify(dySort(q)); };
const DY_AT=/^\d{4}-\d{2}-\d{2}T.*(Z|[+-]\d{2}:?\d{2})$/;
const dyVers=eid=>DAC().filter(a=>a.communication_id===eid).sort((a,b)=>b.version-a.version);
function dyJson(eid,full){ const m=CCM().find(x=>x.id===eid); if(!m) return null; const v=dyVers(eid), a=v[0], ap=v.find(x=>x.approved_at), T=t=>Date.parse(t);
  const st=CTK().filter(t=>t.communication_id===eid).sort((x,y)=>x.created_at<y.created_at?-1:1)[0];
  const o={id:m.id,channel:m.channel,direction:m.direction,words:m.summary||'',happened_at:m.occurred_at,day_only:!!m.day_only,recorded_at:m.created_at,phone_at:m.phone_at||null,pre_diary:!!m.pre_diary,corrects:m.corrects||null,source:m.source||'',
    days_late:Math.max(0,Math.round((T(nzDate(m.created_at))-T(nzDate(m.occurred_at)))/864e5)), tags:dyTags(eid),
    corrections:CCM().filter(c=>c.corrects===eid).sort((x,y)=>x.created_at<y.created_at?-1:1).map(c=>({id:c.id,words:c.summary||'',recorded_at:c.created_at})),
    files:(m.pre_diary||!m.client_key?[]:m.attachments||[]).map(k=>{ const d=PD().find(x=>x.client_key===k)||{}; return {key:k,id:d.id||null,kind:d.kind||null,name:d.name||null,path:d.path||null,thumb_path:d.thumb_path||null,mime_type:d.mime_type||null,removed:!!d.archived_at}; }),
    step:m.step?Object.assign({},m.step,st?(same=>({id:st.id,done_at:same?st.done_at||null:null,changed:!same}))(st.title===m.step.title&&nzDate(st.due_at)===m.step.due_on):{id:null,done_at:null,changed:true}):null,
    clock_off:m.clock_off??null, to_approve:!!a&&!a.approved_at, approved_at:ap?ap.approved_at:null, approved_stale:!!ap&&ap.basis!==dyBasis(eid)};
  if(!full) return o; const b=dyBasis(eid);
  return Object.assign(o,{basis:b,answers:DAN().filter(x=>x.communication_id===eid).sort((x,y)=>x.at<y.at?-1:x.at>y.at?1:x.batch<y.batch?-1:x.batch>y.batch?1:x.n-y.n).map(x=>({question:x.question,answer:x.answer,at:x.at})),
    versions:v.map(x=>({id:x.id,version:x.version,made_by:x.made_by,body:x.body,gaps:x.gaps,flags:x.flags,made_at:x.made_at,approved_at:x.approved_at||null,stale:x.basis!==b})),
    personal:DPE().filter(x=>x.communication_id===eid).sort((x,y)=>x.at<y.at?-1:1).map(x=>({id:x.id,body:x.body,at:x.at})),
    tag_changes:DTC().filter(x=>x.communication_id===eid).sort((x,y)=>x.at<y.at?-1:1).map(x=>({at:x.at,before:x.before,after:x.after}))}); }
function dyClean(tags){ if(tags==null) return []; if(!Array.isArray(tags)||tags.length>30) throw new Error('Too many people and places on one entry'); const out=[];
  for(const t of tags){ const k=(t||{}).kind, i=dyUuid((t||{}).id); if(!['person','property','lead','offer'].includes(k)||!i) throw new Error('Choose who or where from the list');
    const hit=({person:CT(),property:PT(),lead:LD(),offer:DB.property_offers||[]})[k].some(x=>x.id===i), lb=String(t.label||'').replace(/[\x00-\x1f\x7f]/g,' ').trim().slice(0,300);
    const one=hit?{kind:k,id:k==='person'?personKept(i):i}:{kind:k,id:null,label:lb||{person:'Someone',property:'A property',lead:'A lead',offer:'An offer'}[k]};
    if(!out.some(x=>x.kind===one.kind&&x.id===one.id&&(one.id||x.label===one.label))) out.push(one); }
  return out; }
function dyPut(eid,tags){ const L=o=>CCL().push(Object.assign({id:uid(),communication_id:eid,contact_id:null,property_id:null,lead_id:null,offer_id:null,role:'about',matched_by:'manual',gone:{},created_at:now()},o));
  const props=tags.filter(t=>t.kind==='property'&&t.id).map(t=>t.id), used=[];
  tags.filter(t=>t.id&&['lead','offer'].includes(t.kind)).forEach(t=>{ const r=(t.kind==='lead'?LD():DB.property_offers||[]).find(x=>x.id===t.id)||{}, p=props.includes(r.property_id)?r.property_id:null; if(p) used.push(p); L({property_id:p,[t.kind+'_id']:t.id}); });
  props.filter(p=>!used.includes(p)).forEach(p=>L({property_id:p})); tags.filter(t=>t.kind==='person'&&t.id).forEach(t=>L({contact_id:t.id})); tags.filter(t=>!t.id).forEach(t=>L({gone:{[t.kind]:t.label}})); }
// a record deleted outright: its tags keep its name (the database's before-delete triggers). For the tests: window.__diaryGone(kind, id)
window.__diaryGone=(kind,id)=>{ const f={person:'contact_id',property:'property_id',lead:'lead_id',offer:'offer_id'}[kind], T={person:'crm_contacts',property:'properties',lead:'leads',offer:'property_offers'}[kind], r=(DB[T]||[]).find(x=>x.id===id); if(!r) return;
  const nm=kind==='person'?dyName(r):kind==='property'?String(r.address||'').trim()||'A property':kind==='lead'?String(r.place||'').trim()||'A lead':'An offer';
  CCL().filter(x=>x[f]===id).forEach(x=>{ x[f]=null; x.gone=Object.assign({},x.gone||{},{[kind]:nm}); }); DB[T]=DB[T].filter(x=>x!==r); save(); };
const dyDay=(v,m)=>{ if(!/^\d{4}-\d{2}-\d{2}$/.test(String(v||''))||isNaN(Date.parse(v+'T12:00:00Z'))||new Date(v+'T12:00:00Z').toISOString().slice(0,10)!==v) throw new Error(m); return v; };
const dyNoon=d=>{ for(const h of ['00','23']){ const t=new Date((h==='23'?new Date(Date.parse(d+'T00:00:00Z')-864e5).toISOString().slice(0,10):d)+'T'+h+':00:00Z'); if(new Date(t).toLocaleString('en-NZ',{timeZone:'Pacific/Auckland',hour:'numeric',hourCycle:'h23'}).startsWith('12')&&nzDate(t)===d) return t.toISOString(); } return new Date(d+'T00:00:00Z').toISOString(); };
function diaryRpc(name,a){ if(!isAgentMe()) return bad('Agent only');
  const E=id=>{ if(!CCM().some(m=>m.id===id)) throw new Error('Entry not found'); return id; }, me=S.user.email;
  try{
  if(name==='agent_diary_add'){ const p=a.p||{}, w=dyWords(p.words,20000), k=dyUuid(p.client_key); if(!k) throw new Error('The entry needs its own key');
    const ex=CCM().find(m=>m.client_key===k); if(ex) return ok(Object.assign(dyJson(ex.id,true),{existing:true,differs:ex.sent_print!==dyPrint(p)}));
    const ch=p.channel; if(!['call','meeting','sms','email','open_home','door_knock','letter','note','direct_message','sighting','other'].includes(ch)) throw new Error('Choose how');
    let cor=null; if(String(p.corrects||'')){ cor=CCM().find(m=>m.id===p.corrects); if(!cor) throw new Error('The entry to correct is not there'); if(cor.corrects) cor=CCM().find(m=>m.id===cor.corrects); }
    if(!w&&(ch==='note'||ch==='other'||cor)) throw new Error('Write a few words first');
    let at, dayOnly=false; const T=Date.now(), clk=String(p.at_clock)==='true';
    let off=DY_AT.test(p.sent_at||'')?Math.round((T-Date.parse(p.sent_at))/1000):null; if(isNaN(off)||Math.abs(off)<=120) off=null;   // how far out the phone's clock is
    let ph=DY_AT.test(p.phone_at||'')?Date.parse(p.phone_at)+(off||0)*1000:NaN; ph=isNaN(ph)||ph<Date.parse('2020-01-01T00:00:00Z')?null:new Date(Math.min(ph,T)).toISOString();
    if(String(p.on||'')){ dyDay(p.on,'Check the date'); if(p.on>nzDate(T)) throw new Error('That date is in the future'); dayOnly=true; at=new Date(Math.min(Date.parse(dyNoon(p.on)),T)).toISOString(); }
    else if(String(p.at||'')){ let t=DY_AT.test(p.at)?Date.parse(p.at):NaN; if(isNaN(t)) throw new Error('Check the date'); if(clk) t+=(off||0)*1000; if(t>T+(clk?36e5:12e4)) throw new Error('That date is in the future'); at=new Date(Math.min(t,T)).toISOString(); }
    else at=ph||now(); if(at<'1990-01-01') throw new Error('Check the date');
    let files=[]; if(Array.isArray(p.files)){ if(p.files.length>20) throw new Error('Up to 20 photos on one entry'); if(p.files.some(f=>!dyUuid(f))) throw new Error('Each photo needs its own key'); files=p.files.slice(); }
    const src=['diary','person','property','lead'].includes(p.source)?p.source:'diary', dir=['note','sighting'].includes(ch)?'internal':['in','out','internal'].includes(p.direction)?p.direction:'out';
    const ti=lTxt(p.step||{},'title',200); if(ti) dyDay((p.step||{}).due_on,'Choose the day');
    const tags=dyClean(cor&&p.tags==null?dyTags(cor.id).filter(t=>t.id):p.tags);
    const busy=+localStorage.getItem('mockDiaryBusy')||0; if(busy>0){ localStorage.setItem('mockDiaryBusy',String(busy-1)); throw new Error('Busy, try again'); }
    const m={id:uid(),channel:ch,direction:dir,occurred_at:at,day_only:dayOnly,phone_at:ph,summary:w||null,source:src,client_key:k,corrects:cor?cor.id:null,attachments:files,step:ti?{title:ti,due_on:p.step.due_on}:null,clock_off:off,sent_print:dyPrint(p),pre_diary:false,created_at:stamp()}; CCM().push(m); dyPut(m.id,tags);
    if(cor&&p.tags==null) CCL().filter(x=>x.communication_id===cor.id&&Object.keys(x.gone||{}).length).forEach(x=>CCL().push(Object.assign({},x,{id:uid(),communication_id:m.id,contact_id:null,property_id:null,lead_id:null,offer_id:null})));
    if(!['sighting','note'].includes(ch)&&!cor) tags.filter(t=>t.kind==='person'&&t.id).forEach(t=>{ const c=CT().find(x=>x.id===t.id); if(!c.last_contacted_at||c.last_contacted_at<at) c.last_contacted_at=at; });
    if(ti){ let ld=(tags.find(t=>t.kind==='lead'&&t.id)||{}).id||null; if(ld&&CTK().some(t=>t.lead_id===ld&&!t.done_at)) ld=null;
      CTK().push({id:uid(),title:ti,due_at:nzDue(p.step.due_on),done_at:null,contact_id:(tags.find(t=>t.kind==='person'&&t.id)||{}).id||null,property_id:(tags.find(t=>t.kind==='property'&&t.id)||{}).id||null,source:'diary',lead_id:ld,communication_id:m.id,created_at:stamp(),updated_at:now()}); }
    save(); return ok(Object.assign(dyJson(m.id,true),{existing:false,differs:false})); }
  if(name==='agent_diary_get') return ok(dyJson(E(a.p_id),true));
  if(name==='agent_diary_list'){ const p=a.p||{}, f=p.filter||'', n=/^\d{1,3}$/.test(String(p.limit??''))?Math.max(1,Math.min(100,+p.limit)):40, b=p.before||{}, bat=Date.parse(b.at), ws=String(p.q||'').slice(0,200).trim().toLowerCase().split(/\s+/).filter(Boolean);
    if(['person','property','lead'].some(k=>String(p[k]||'')&&!dyUuid(p[k]))) throw new Error('Choose who or where from the list');
    const links=m=>CCL().filter(x=>x.communication_id===m.id), pend=m=>{ const v=dyVers(m.id)[0]; return !!v&&!v.approved_at; };
    const L=CCM().filter(m=>(isNaN(bat)||!b.id||Date.parse(m.occurred_at)<bat||(Date.parse(m.occurred_at)===bat&&m.id<b.id))&&(f!=='calls'||m.channel==='call')&&(f!=='in_person'||['meeting','open_home','door_knock'].includes(m.channel))&&(f!=='to_approve'||pend(m))
      &&(!p.person||links(m).some(x=>x.contact_id===p.person))&&(!p.lead||links(m).some(x=>x.lead_id===p.lead))
      &&(!p.property||links(m).some(x=>x.property_id===p.property||(LD().find(l=>l.id===x.lead_id)||{}).property_id===p.property||((DB.property_offers||[]).find(o=>o.id===x.offer_id)||{}).property_id===p.property))
      &&ws.every(w=>[m.summary,m.subject].concat(dyTags(m.id).map(t=>t.label),DAN().filter(x=>x.communication_id===m.id).map(x=>x.answer)).some(x=>String(x||'').toLowerCase().includes(w))))
      .sort((x,y)=>Date.parse(y.occurred_at)-Date.parse(x.occurred_at)||(x.id<y.id?1:-1));
    return ok({entries:L.slice(0,n).map(m=>dyJson(m.id,false)),more:L.length>n,to_approve:CCM().filter(pend).length}); }
  if(name==='agent_diary_tags'){ const id=E(a.p_id); if(!Array.isArray(a.p_tags)) throw new Error('Nothing to save'); const names=()=>dyTags(id).map(({removed,...t})=>t), had=names(), tags=dyClean(a.p_tags); if(tags.some(t=>!t.id)) throw new Error('One of those has been removed. Choose again');
    const was=dyTags(id).filter(t=>t.id).map(t=>({kind:t.kind,id:t.id})), K=t=>t.kind+t.id; if(was.map(K).sort().join()===tags.map(K).sort().join()) return ok(dyJson(id,true));
    DB.crm_communication_links=CCL().filter(x=>x.communication_id!==id||Object.keys(x.gone||{}).length); CCL().filter(x=>x.communication_id===id).forEach(x=>Object.assign(x,{contact_id:null,property_id:null,lead_id:null,offer_id:null}));
    dyPut(id,tags); DTC().push({id:uid(),communication_id:id,at:stamp(),by:me,before:had,after:names()}); save(); return ok(dyJson(id,true)); }
  if(name==='agent_diary_answer'){ const id=E(a.p_id), it=a.p_items; if(!dyUuid(a.p_batch)||!Array.isArray(it)||it.length<1||it.length>20) throw new Error('Nothing to save');
    const had=DAN().find(x=>x.batch===a.p_batch); if(had){ if(had.communication_id!==id) throw new Error('Those answers are on another entry');
      return ok(Object.assign(dyJson(id,true),{differs:JSON.stringify(DAN().filter(x=>x.batch===a.p_batch).sort((x,y)=>x.n-y.n).map(x=>[x.question,x.answer]))!==JSON.stringify(it.map(x=>[dyWords(x.question,400).trim(),dyWords(x.answer,5000)]))})); }
    const at=stamp(), rows=it.map((x,i)=>{ const q=dyWords(x.question,400).trim(); if(!q) throw new Error('Nothing to save'); return {id:uid(),communication_id:id,batch:a.p_batch,n:i+1,question:q,answer:dyWords(x.answer,5000),at,by:me}; }); DAN().push(...rows); save(); return ok(dyJson(id,true)); }
  if(name==='agent_diary_personal'){ const w=dyWords(a.p_body,10000), id=E(a.p_id); if(!dyUuid(a.p_key)||!w) throw new Error('Write a few words first');
    const had=DPE().find(x=>x.client_key===a.p_key); if(had&&had.communication_id!==id) throw new Error('That note is on another entry'); if(!had) DPE().push({id:uid(),communication_id:id,client_key:a.p_key,body:w,at:stamp(),by:me}); save(); return ok(Object.assign(dyJson(id,true),{differs:!!had&&had.body!==w})); }
  if(name==='agent_diary_account_edit'){ const w=dyWords(a.p_body,20000).replace(/^[ \n\t]+|[ \n\t]+$/g,''), id=E(a.p_id); if(!w) throw new Error('Write a few words first'); if(!/^[0-9a-f]{32}$/.test(a.p_basis||'')) throw new Error('Open the entry again, then save'); const v=dyVers(id)[0], lo=s=>String(s||'').toLowerCase();
    if((v?v.id:null)!==(a.p_from||null)) throw new Error('There is a newer version. Open it and try again'); if(v&&v.body===w&&v.basis===a.p_basis) return ok(dyJson(id,true));
    const flags=(v?v.flags||[]:[]).filter(f=>!(f.kind==='word'&&!lo(w).includes(lo(f.find)))&&!(f.kind==='left'&&lo(w.replace(/\s+/g,' ')).includes(lo(f.find))));
    DAC().push({id:uid(),communication_id:id,version:v?v.version+1:1,made_by:'tim',model:null,body:w,gaps:v?v.gaps:[],flags,basis:a.p_basis,made_at:stamp(),approved_at:null,approved_by:null}); save(); return ok(dyJson(id,true)); }
  if(name==='agent_diary_account_approve'){ const v=DAC().find(x=>x.id===a.p_account); if(!v) throw new Error('Account not found'); if(v.approved_at) return ok(dyJson(v.communication_id,true));
    if(DAC().some(x=>x.communication_id===v.communication_id&&x.version>v.version)) throw new Error('There is a newer version. Open it and try again');
    if(v.basis!==dyBasis(v.communication_id)) throw new Error('You have added to this entry since the account was written. Write it up again, or edit it, then approve it');
    v.approved_at=now(); v.approved_by=me; save(); return ok(dyJson(v.communication_id,true)); }
  const steps=()=>CTK().filter(t=>t.source==='diary'&&!t.lead_id&&t.communication_id&&!t.done_at).sort((x,y)=>x.due_at<y.due_at?-1:x.due_at>y.due_at?1:x.id<y.id?-1:1).map(t=>({id:t.id,title:t.title,due_at:t.due_at,entry_id:t.communication_id,tags:dyTags(t.communication_id)}));
  if(name==='agent_diary_steps') return ok(steps());
  if(name==='agent_diary_step_done'){ const t=CTK().find(x=>x.id===a.p_task&&x.source==='diary'&&!x.lead_id&&!x.done_at); if(t){ t.done_at=now(); t.updated_at=now(); save(); } return ok(steps()); }
  }catch(e){ return bad(e.message); }
  return bad('unknown rpc '+name); }
// fn/diary_ai_handler.ts, as the page sees it: the soft answers are ok:false with the message to show
function diaryAiInvoke(b){ const w=+localStorage.getItem('diaryAiDelay')||0; if(w&&!b._late) return new Promise(r=>setTimeout(r,w)).then(()=>diaryAiInvoke(Object.assign({},b,{_late:1})));
  if(offline()) return Promise.resolve({data:null,error:{name:'FunctionsFetchError',message:'Failed to send a request to the Edge Function'}}); if(!isAgentMe()) return fnErr(403,{error:'Not allowed'});
  if(!dyUuid(b.entry_id)) return fnErr(400,{error:'Bad request'}); const m=CCM().find(x=>x.id===b.entry_id); if(!m) return fnErr(404,{ok:false,error:'Entry not found'});
  const md=localStorage.getItem('diaryAi'), soft=(reason,message)=>ok({ok:false,reason,message}); if(!m.summary||md==='nothing') return soft('nothing','There are no words on this entry yet.');
  if(md==='off') return soft('off',"The AI isn't switched on yet."); (DB.ai_calls||=[]).push({id:DB.ai_calls.length+1,at:now(),purpose:b.mode==='diary_questions'?'diary questions':'diary account',model:'claude-sonnet-5-5',ok:md!=='fail',files:0,agent:S.user.email}); save();
  if(md==='fail') return soft('failed',"The AI didn't answer this time. Your words are safe. Try again in a minute.");
  if(b.mode==='diary_questions') return ok({ok:true,questions:JSON.parse(localStorage.getItem('diaryQuestions')||'[]')});
  if(md==='changed') return soft('changed','This entry changed while it was being written up. Open it again to see what is there now.');
  const r=Object.assign({body:'A tidied account.',gaps:[],flags:[]},JSON.parse(localStorage.getItem('diaryAccount')||'{}')), v=dyVers(m.id)[0], x={id:uid(),communication_id:m.id,version:v?v.version+1:1,made_by:'ai',model:'claude-sonnet-5-5',body:r.body,gaps:r.gaps,flags:r.flags,basis:dyBasis(m.id),made_at:stamp(),approved_at:null,approved_by:null};
  DAC().push(x); save(); return ok({ok:true,account_id:x.id}); }
function rpc(name,a,o){ logCall('rpc:'+name); if(o&&(o.get||o.head)) urlArg('rpc:'+name,'args',a); try{ if(localStorage.getItem('mockFailRpc')===name) return bad('Failed to fetch'); if(localStorage.getItem('mockFaultRpc')===name) return bad('made-up database fault'); }catch(_){}
  // mockFailNth = '<function name>:<n>': only the n-th call to it since it was set fails (the signal drops for one call); it clears itself after
  try{ const f=(localStorage.getItem('mockFailNth')||'').split(':'); if(f[0]===name){ const c=(+localStorage.getItem('mockFailNthSeen')||0)+1; localStorage.setItem('mockFailNthSeen',String(c)); if(c===+f[1]){ localStorage.removeItem('mockFailNth'); localStorage.removeItem('mockFailNthSeen'); return bad('Failed to fetch'); } } }catch(_){}   // mockFailRpc = a function name: calling it fails, as with no signal
  // mockRpcError = {name, message}: calling that function fails with that message (a refusal, not a lost connection)
  try{ const fe=JSON.parse(localStorage.getItem('mockRpcError')||'null'); if(fe&&fe.name===name) return bad(fe.message); }catch(_){}
  // mockSlowRpc = {name: ms}: that function answers late (a slow connection)
  try{ const w=(JSON.parse(localStorage.getItem('mockSlowRpc')||'null')||{})[name]; if(w&&!(o&&o._late)) return new Promise(r=>setTimeout(r,w)).then(()=>rpc(name,a,Object.assign({},o,{_late:true}))); }catch(_){}
  if(SHELF_RPCS.includes(name)) return shelfRpc(name,a||{},S&&S.user);   // 058
  if(DBL_RPCS.includes(name)) return dblRpc(name,a||{},S&&S.user);   // 097
  if(BD_RPCS.includes(name)) return bdRpc(name,a||{});   // 085
  if(TL_RPCS.includes(name)) return tlRpc(name,a||{},S&&S.user);   // 073: its writers save for themselves; a read stores nothing else
  if(LEAD_RPCS.includes(name)||DIARY_RPCS.includes(name)){ if(offline()) return bad('Failed to fetch');   // 060: no signal, the lead functions fail as they would
    const r=DIARY_RPCS.includes(name)?diaryRpc(name,JSON.parse(JSON.stringify(a||{}))):leadRpc(name,a||{},S&&S.user);   // 059, 100
    // 060: mockLoseReply = a function name: the next call to it is done by the database, but its reply is lost on the way back (clears itself)
    // mockLoseReplyMsg: the answer that comes back instead (default a lost signal; e.g. a gateway error after the database had finished)
    try{ if(localStorage.getItem('mockLoseReply')===name){ localStorage.removeItem('mockLoseReply'); const m=localStorage.getItem('mockLoseReplyMsg')||'Failed to fetch'; localStorage.removeItem('mockLoseReplyMsg'); return r.then(()=>({data:null,error:{message:m}})); } }catch(_){}
    return r; }
  if(['agent_fv_start','agent_inspection_start','agent_appraisal_create'].includes(name)&&a&&a.p_property&&propRemoved(a.p_property)) return bad('This property file is in Removed. Bring it back first');   // 058 removed_file_guard
  if(name==='agent_appraisal_photo_add'){ const r=photoAdd(a||{});   // 080. mockLoseReply = its name: filed, but the answer is lost on the way back (clears itself)
    try{ if(localStorage.getItem('mockLoseReply')===name&&!offline()){ localStorage.removeItem('mockLoseReply'); return r.then(()=>({data:null,error:{message:'Failed to fetch'}})); } }catch(_){}
    return r; }
  if(['agent_photo_order_save','agent_photos_do','agent_appraisal_photo_order','agent_appraisal_photos_remove'].includes(name)){   // 080: mockLoseReply as above; mockHomeDelay = ms: the answer comes late; mockHomeFail = a message: refused with it
    let lose=false, dl=0, no=''; try{ lose=localStorage.getItem('mockLoseReply')===name; dl=+localStorage.getItem('mockHomeDelay')||0; no=localStorage.getItem('mockHomeFail')||''; }catch(_){}
    const go=()=>{ if(no) return bad(no); const r=homeRpc(name,a||{}); if(lose&&!offline()){ localStorage.removeItem('mockLoseReply'); return r.then(()=>({data:null,error:{message:'Failed to fetch'}})); } return r; };
    return dl?new Promise(r=>setTimeout(()=>go().then(r),dl)):go(); }
  // 063: agent_repo_add_person goes with the store's other functions
if(['agent_repo_add','agent_repo_add_person','agent_repo_set','agent_repo_share','agent_repo_archive','vendor_repo_list','agent_property_export'].includes(name)) return repoRpc(name,a); if(localStorage.getItem('trHang')==='1'&&['get_translations','set_my_language'].includes(name)) return new Promise(()=>{}); const before=new Map((DB.agreements||[]).map(x=>[x.id,JSON.parse(JSON.stringify(x))]));
  if(name==='agent_area_reports') return rpcInner(name,a);   // 098: a list read on every lead, person and property: it changes nothing, so nothing is written back
  // mockSaveDelay = ms: the inspection save answers late, as on a slow connection (the work is done when the answer arrives)
  // mockRpcDelay = ms: every function call answers late (the shared records' button notes: "Saving..." while it waits)
  let rd=0; try{ rd=+localStorage.getItem('mockRpcDelay')||0; }catch(_){} if(rd) return new Promise(r=>setTimeout(()=>{ const out=rpcInner(name,a); save(); Promise.resolve(out).then(r); },rd));
  let dl=0; try{ dl=+localStorage.getItem('mockSaveDelay')||0; }catch(_){} if(dl&&name==='agent_inspection_save') return new Promise(r=>setTimeout(()=>{ const out=rpcInner(name,a); save(); r(out); },dl));
  const res=rpcInner(name,a); (DB.agreements||[]).forEach(x=>{ const o=before.get(x.id); if(o&&JSON.stringify(o)!==JSON.stringify(x)) syncAgreement(x,o); }); save(); return res; }
// migration 033: a new appraisal report and saving its set-up, with the same rules as the database functions (agent only; an
// address already on file is chosen, not filed twice; the wording guard over every string a vendor can read; each range's low below
// its high; a sent appraisal never changes; 'sent' is never set here). localStorage mockApprCalls: every call, for the tests.
// 050: text under feeBlurb or feePreamble may name the fee in words, never a figure; "as is" is refused everywhere
function apprWording(v){ const out=[], fee=[]; const walk=(x,f)=>{ if(typeof x==='string') (f?fee:out).push(x); else if(Array.isArray(x)) x.forEach(y=>walk(y,f)); else if(x&&typeof x==='object') Object.keys(x).forEach(k=>walk(x[k],f||k==='feeBlurb'||k==='feePreamble')); }; walk(v,false); const t=out.join(' '), F=fee.join(' ');
  if(/\bas[\s-]+is\b/i.test(t)||/\bas[\s-]+is\b/i.test(F)) return 'Please write "current condition" rather than "as is".'; if(/\b(fees?|commissions?)\b/i.test(t)) return 'Fees and commission are never shown on an appraisal.';
  if(/[0-9$%]|\bper ?cent\b|\bpercent\b/i.test(F)) return 'The closing words and the opening line of Your priorities can mention fees, but never a figure. Take out any numbers, dollar signs or percentages.'; return ''; }
// ── migration 048: appraisal templates, with the same rules as the database functions (agent only; set-up only, as
// appraisal_template_clean keeps it; the wording guard; one fallback default; archived, never deleted). Seeded, the first time the table
// is read, with the three templates the migration seeds (APPR.TEMPLATE_SEEDS). localStorage mockTplCalls: every call, for the tests.
function tplSeed(){ if(Array.isArray(DB.appraisal_templates)||!(window.APPR&&window.APPR.TEMPLATE_SEEDS)) return;
  DB.appraisal_templates=window.APPR.TEMPLATE_SEEDS.map(t=>({id:uid(),name:t.name,suburbs:t.suburbs.slice(),setup:JSON.parse(JSON.stringify(t.setup)),is_default:t.is_default,archived_at:null,created_at:now(),updated_at:now()})); save(); }
function tplRpc(name,a,me){ if(offline()) return bad('Failed to fetch');
  try{ const l=JSON.parse(localStorage.getItem('mockTplCalls')||'[]'); l.push({name,a}); localStorage.setItem('mockTplCalls',JSON.stringify(l)); }catch(_){}
  if(!isAgentMe()) return bad('Agent only'); tplSeed();
  const TT=()=>(DB.appraisal_templates||=[]), c=v=>JSON.parse(JSON.stringify(v)), sq=x=>String(x==null?'':x).replace(/\s+/g,' ').trim();
  const order=l=>l.slice().sort((x,y)=>(!!x.archived_at-!!y.archived_at)||(y.is_default-x.is_default)||(x.name.toLowerCase()<y.name.toLowerCase()?-1:x.name.toLowerCase()>y.name.toLowerCase()?1:0)||(x.created_at<y.created_at?-1:1));
  const find=id=>TT().find(x=>x.id===id);
  if(name==='agent_appraisal_templates_list') return ok(c(order(TT().filter(t=>a.p_archived||!t.archived_at))));
  if(name==='agent_appraisal_template_save'){
    if(a.p_setup!=null&&(typeof a.p_setup!=='object'||Array.isArray(a.p_setup))) return bad('The set-up must be a set of choices');
    if(JSON.stringify(a.p_setup||'').length>200000) return bad('Too much to save at once');
    let subs=null; if(a.p_suburbs!=null){ const seen=new Set(); subs=[]; a.p_suburbs.map(sq).forEach(x=>{ if(x&&!seen.has(x.toLowerCase())){ seen.add(x.toLowerCase()); subs.push(x); } });
      if(subs.length>40) return bad('A template can suit up to 40 suburbs'); if(subs.some(x=>x.length>60)) return bad('A suburb name is too long'); }
    const st=a.p_setup==null?null:window.APPR.templateClean(a.p_setup), nm=sq(a.p_name);
    if(!a.p_id&&!nm) return bad('Give the template a name'); if(a.p_id&&a.p_name!=null&&!nm) return bad('Give the template a name'); if(nm.length>80) return bad('Keep the name under 80 characters');
    const w=apprWording([nm,subs||[],st]); if(w) return bad(w);
    let t; if(!a.p_id){ t={id:uid(),name:nm,suburbs:subs||[],setup:st||{v:1},is_default:false,archived_at:null,created_at:now(),updated_at:now()}; TT().push(t); }
    else { t=find(a.p_id); if(!t) return bad('Template not found'); if(t.archived_at) return bad('This template is archived. Restore it to change it');
      if(a.p_name!=null) t.name=nm; if(subs) t.suburbs=subs; if(st) t.setup=st; t.updated_at=now(); }
    save(); return ok(c(t)); }
  if(name==='agent_appraisal_template_duplicate'){ const t=find(a.p_id); if(!t) return bad('Template not found');
    const n={id:uid(),name:('Copy of '+t.name).slice(0,80),suburbs:[],setup:window.APPR.templateClean(t.setup),is_default:false,archived_at:null,created_at:now(),updated_at:now()}; TT().push(n); save(); return ok(c(n)); }
  if(name==='agent_appraisal_template_archive'){ const t=find(a.p_id); if(!t) return bad('Template not found'); const arch=a.p_archive!==false;
    if(arch&&t.is_default) return bad('This is the fallback template. Choose another as the fallback first'); t.archived_at=arch?(t.archived_at||now()):null; t.updated_at=now(); save(); return ok(c(t)); }
  if(name==='agent_appraisal_template_set_default'){ const t=find(a.p_id); if(!t) return bad('Template not found'); if(t.archived_at) return bad('This template is archived. Restore it first');
    TT().forEach(x=>{ if(x.is_default&&x.id!==t.id){ x.is_default=false; x.updated_at=now(); } }); t.is_default=true; t.updated_at=now(); save(); return ok(c(t)); }
  return bad('Unknown function '+name); }
function appraisalRpc(name,a,me){ if(offline()) return bad('Failed to fetch');
  try{ const l=JSON.parse(localStorage.getItem('mockApprCalls')||'[]'); l.push({name,a}); localStorage.setItem('mockApprCalls',JSON.stringify(l)); }catch(_){}
  if(!isAgentMe()) return bad('Agent only');
  const AV=()=>(DB.appraisal_views||=[]), norm=s=>String(s||'').replace(/\s+/g,' ').trim();
  // 039 agent_appraisal_suburb_sales: what Tim's live page draws for "Everything that sold in ...", the same value a sealed copy is built from
  if(name==='agent_appraisal_suburb_sales'){ const r=AV().find(v=>v.id===a.p_id); if(!r) return bad('Appraisal not found'); return ok(JSON.parse(JSON.stringify(apSuburbSales((r.setup||{}).suburb)))); }
  if(name==='agent_appraisal_create'){ let pid=a.p_property||null, addr=norm(a.p_address), made=false, likes=[]; const k=norm(a.p_kind)||'standard';
    if(!['standard','bespoke'].includes(k)) return bad('Unknown kind of appraisal');
    /* 048: with a template, the new appraisal's set-up is a copy of the template's (set-up only), with which one it began from */
    let tset={v:1}; if(a.p_template){ tplSeed(); const t=(DB.appraisal_templates||[]).find(x=>x.id===a.p_template&&!x.archived_at); if(!t) return bad("That template isn't available. Choose another"); tset=Object.assign(window.APPR.templateClean(t.setup),{template:{id:t.id,name:t.name}}); }
    if(!pid){ if(addr.length<3) return bad('Add the address'); if(addr.length>300) return bad('That address is too long'); if(PT().some(p=>norm(p.address).toLowerCase()===addr.toLowerCase())) return bad('That address is already on file. Choose it from the list');
      /* 034: a near-duplicate ('same') is refused, naming the property on file, unless Tim says it's a different property (p_different), which is recorded */ likes=PT().slice().sort((x,y)=>(x.created_at<y.created_at?-1:1)).filter(p=>window.APPR.addrSame(p.address,addr)).map(p=>({id:p.id,address:p.address})); if(likes.length&&!a.p_different) return bad('That address is already on file as "'+likes[0].address+'". Choose it from the list, or choose "It\'s a different property"'); }
    else { const p=PT().find(x=>x.id===pid); if(!p) return bad('Property not found'); addr=norm(p.address); }
    const w=apprWording(addr); if(w) return bad(w);
    if(!pid){ pid=newProp(addr).id; made=true; }
    const r={id:uid(),property_id:pid,title:addr?addr+': Market Appraisal':'Market appraisal',address:addr,prepared_for:'',prepared_on:null,status:'draft',sections:[],fields:{},setup:JSON.parse(JSON.stringify(tset)),kind:k,private_notes:'',created_by:me.email,created_at:now(),updated_at:now()};
    AV().push(r); if(made&&likes.length) (DB.property_events||=[]).push({id:(DB.property_events||[]).length+1,property_id:pid,agreement_id:null,at:now(),actor:me.email,kind:'filed_as_different',detail:{address:addr,like:likes,appraisal_id:r.id}});
    save(); return ok({appraisal_id:r.id,property_id:pid,created_property:made}); }
  const r=AV().find(x=>x.id===a.p_id); if(!r) return bad('Appraisal not found');
  if(r.status==='sent') return bad('This appraisal has been sent, and a sent copy never changes');
  const isObj_=x=>x&&typeof x==='object'&&!Array.isArray(x);
  if(a.p_setup!=null&&!isObj_(a.p_setup)) return bad('The set-up must be a set of choices'); if(a.p_fields!=null&&!isObj_(a.p_fields)) return bad('The figures must be a set of fields'); if(a.p_sections!=null&&!Array.isArray(a.p_sections)) return bad('The sections must be a list');
  if(a.p_status!=null&&!['draft','ready','presented','archived'].includes(a.p_status)) return bad("That status can't be set here");
  const w=apprWording([a.p_sections,a.p_fields,a.p_setup,a.p_title,a.p_prepared_for]); if(w) return bad(w);
  if(a.p_fields&&'ranges' in a.p_fields){ if(!Array.isArray(a.p_fields.ranges)) return bad('Each range needs a low and a high figure'); for(const x of a.p_fields.ranges){ if(!isObj_(x)||typeof x.low!=='number'||typeof x.high!=='number'||!(x.low>0)||!(x.high>0)) return bad('Each range needs a low and a high figure'); if(x.low>=x.high) return bad('The low figure must be below the high figure ('+(x.option||x.key||'a range')+')'); } }
  const c=v=>JSON.parse(JSON.stringify(v));
  if(a.p_setup!=null) r.setup=c(a.p_setup); if(a.p_fields!=null) r.fields=c(a.p_fields); if(a.p_sections!=null) r.sections=c(a.p_sections); if(a.p_setup!=null||a.p_sections!=null) avSort(r);   // 080
  if(a.p_title!=null) r.title=a.p_title; if(a.p_prepared_for!=null) r.prepared_for=a.p_prepared_for; if(a.p_private_notes!=null) r.private_notes=a.p_private_notes; if(a.p_status!=null) r.status=a.p_status;
  r.prepared_on=r.prepared_on||new Date().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'}); r.updated_at=now(); save(); return ok(c(r)); }
// ── migration 034 (LW3 phase C): comparables, photos, the never-mix list and the market store, mirroring the database ──
// localStorage mockLw3cCalls: every 034 function call, for the tests. mockSendFlag = '1' stands for phase E's send function (it
// alone may set 'sent'). Photos: bucket 'appraisal-media', kept in DB.storage_objects with the bucket named, as storage.objects.
const LW3C_TABLES=['header_clips','appraisal_comps','appraisal_media','suburb_groups','market_months','market_sales','appraisal_reports','appraisal_buyer_checks','appraisal_assets','appraisal_drafts','tim_reviews',
  'appraisal_snapshots','appraisal_versions','appraisal_mail','appraisal_events','appraisal_vendor_plans','appraisal_doc_opens','appraisal_priorities','std_documents','std_document_versions','appraisal_doc_mail','sale_corrections','property_notes','storage_alerts','storage_watch_settings','sale_removals','for_sale_homes','copy_alerts','named_shares','appraisal_withdrawals','appraisal_share_mail'];   // 092: Tim reads; only the functions write   // 067: Tim reads; only the functions write   // 054: Tim reads; only the functions write   // 051: Tim reads; only the functions write   // 050: Tim reads; only the functions write   // 049: what a vendor opened (Tim reads; only the function writes)   // 037: Tim reads; only the functions write; vendors none   // 035: reports and buyer checks (Tim reads; only the functions write); 036: assets (Tim adds, reads, removes; never updates), drafts and reviews (Tim reads; only the functions write)
const AVB='appraisal-video', AV_MIME=['video/mp4','video/webm','video/quicktime'];
const AMB='appraisal-media', AM_MIME=['image/jpeg','image/png','image/webp'];
const SENT_MSG='This appraisal has been sent, and a sent copy never changes';
// 041: the private header library bucket and its clips
const HLB_M='header-library', HL_MIME=['video/mp4','image/jpeg','image/png','image/webp'];
const hlUsed=id=>(DB.appraisal_snapshots||[]).some(s=>s.content&&s.content.assets&&id in s.content.assets)||(DB.appraisal_views||[]).some(v=>((v.setup||{}).headerOpt||{}).clip===id||(Array.isArray(v.sections)?v.sections:[]).some(e=>e&&e.clip===id));
function headerLibBucket(){ return {
  upload:(p,blob,o)=>{ logCall('up:'+HLB_M+':'+p); if(offline()) return netFail(); if(!isAgentMe()) return bad('new row violates row-level security policy');
    if(!/^(clips|stills)\/[^/]+$/.test(String(p))&&!/^photos\/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}(\.thumb)?\.jpg$/.test(String(p))) return bad('new row violates row-level security policy');
    if(SO()[p]) return Promise.resolve({data:null,error:{message:'The resource already exists',statusCode:'409'}});
    const mime=(o&&o.contentType)||blob.type; if(!HL_MIME.includes(mime)) return bad('mime type '+mime+' is not supported'); if(blob.size>52428800) return bad('The object exceeded the maximum allowed size');
    SO()[p]={size:blob.size,mime,bucket:HLB_M}; (window.__repoBlobs||={})[p]=blob; blobKeep(p,blob); save(); return ok({path:p}); },   // kept across page loads, as storage keeps it
  createSignedUrl:p=>{ if(offline()) return netFail(); if(!isAgentMe()||!SO()[p]||SO()[p].bucket!==HLB_M) return bad('Object not found'); const bl=(window.__repoBlobs||{})[p]; return ok({signedUrl:bl?URL.createObjectURL(bl):(SO()[p].mime==='video/mp4'?'data:video/mp4;base64,':PNG1)}); },
  // 080: several links at once, and the file itself (the sales report picture's photos)
  createSignedUrls:async ps=>{ const out=[]; for(const p of ps||[]){ const r=await headerLibBucket().createSignedUrl(p); if(r.error&&offline()) return r; out.push({path:p,signedUrl:r.data?r.data.signedUrl:null,error:r.error?'Object not found':null}); } return ok(out); },
  download:p=>{ if(offline()) return netFail(); const bl=(window.__repoBlobs||{})[p]; return isAgentMe()&&SO()[p]&&SO()[p].bucket===HLB_M&&bl?ok(bl):bad('Object not found'); },
  remove:(ps)=>{ if(offline()) return netFail(); if(!isAgentMe()) return ok([]); const gone=(ps||[]).filter(p=>SO()[p]&&SO()[p].bucket===HLB_M&&!(DB.header_clips||[]).some(c=>c.path===p||c.still_path===p)); gone.forEach(p=>{ delete SO()[p]; }); save(); return ok(gone.map(name=>({name}))); } }; }
const avSent=id=>(DB.appraisal_views||[]).some(v=>v.id===id&&v.status==='sent');
function avGuard(op,payload,rows){ const list=Array.isArray(payload)?payload:[payload];
  if(op==='update'){ rows.forEach(r=>{ if(r.status==='sent') throw new Error(SENT_MSG); const n=Object.assign({},r,payload);
    if(n.status==='sent'&&localStorage.getItem('mockSendFlag')!=='1') throw new Error('An appraisal is marked sent only by sending it');
    if(['title','sections','fields','setup','prepared_for','address'].some(k=>k in payload&&!same(payload[k],r[k]))){ const w=apprWording([n.title,n.sections,n.fields,n.setup,n.prepared_for||'',n.address||'']); if(w) throw new Error(w); }
      if(rows.length===1&&('setup' in payload||'sections' in payload)){ const x=avSorted(r.property_id,n.setup,n.sections); if('setup' in payload) payload.setup=x.setup; if('sections' in payload) payload.sections=x.sections; } }); return; }   // 080: the trigger
  list.forEach(n=>{ avSort(n); if(n.status==='sent'&&localStorage.getItem('mockSendFlag')!=='1') throw new Error('An appraisal is marked sent only by sending it'); const w=apprWording([n.title||'',n.sections||[],n.fields||{},n.setup||{},n.prepared_for||'',n.address||'']); if(w) throw new Error(w); }); }
// 080 (guard_appraisal_media): a photo's preview sits beside it under the photo's own name, is in storage and is a JPEG
function amThumb(n){ if(!n.thumb_path) return; if(n.thumb_path!==String(n.path).replace(/\.[^./]*$/,'')+'.thumb.jpg') throw new Error('A preview is stored beside its photo');
  const o=SO()[n.thumb_path]; if(!o||o.bucket!==AMB||o.mime!=='image/jpeg') throw new Error("The preview isn't in storage yet. Try again"); }
// 080 agent_appraisal_photo_add: a comparable's photo from the phone's queue, filed once, with the database's checks in its order and its
// words. localStorage mockPhotoCalls: every call that reached the database, for the tests
function photoAdd(a){ if(offline()) return netFail(); if(!isAgentMe()) return bad('Only Tim can add to an appraisal');
  try{ const l=JSON.parse(localStorage.getItem('mockPhotoCalls')||'[]'); l.push(a); localStorage.setItem('mockPhotoCalls',JSON.stringify(l)); }catch(_){}
  const it=a.p_item, M=()=>(DB.appraisal_media||=[]), has=(m,ex)=>ok({id:m.id,path:m.path,existing:ex}); if(!it||typeof it!=='object'||Array.isArray(it)) return bad('Nothing to file');
  if(!/^[0-9a-f]{8}-?([0-9a-f]{4}-?){3}[0-9a-f]{12}$/i.test(String(it.key||''))) return bad('Each photo needs its own key');
  const pre='appraisals/'+a.p_appraisal+'/comps/'+a.p_comp+'/'+it.key+'.', src=it.source||'upload'; if(!['jpg','png','webp'].some(x=>it.path===pre+x)) return bad('A photo is stored at its own key');
  if(!['upload','folder','library'].includes(src)) return bad('Say where the photo came from');
  const ex=M().find(m=>m.path===it.path); if(ex) return has(ex,true);
  const v=(DB.appraisal_views||[]).find(x=>x.id===a.p_appraisal); if(!v) return bad('Appraisal not found'); if(v.status==='sent') return bad(SENT_MSG);
  if(!(DB.appraisal_comps||[]).some(c=>c.id===a.p_comp&&c.appraisal_id===a.p_appraisal)) return bad("That comparable isn't on this appraisal");
  const nm=String(it.name||'').replace(/[\x00-\x1f\x7f]/g,'').slice(0,200), twin=(src==='library'&&nm||/^reinz_[0-9]+_[0-9a-f]+\.jpg$/.test(nm))&&M().find(m=>m.comp_id===a.p_comp&&m.file_name===nm); if(twin) return has(twin,true);
  const o=SO()[it.path]; if(!o||o.bucket!==AMB) return bad("The photo isn't in storage yet. Try again"); if(String(o.size)!==String(it.size_bytes)||o.mime!==it.mime_type) return bad("The stored photo doesn't match what the phone sent");
  const px=x=>/^[1-9]\d{0,4}$/.test(String(x??''))?+x:null, row={id:uid(),appraisal_id:a.p_appraisal,comp_id:a.p_comp,path:it.path,thumb_path:it.thumb_path||null,file_name:nm,width:px(it.width),height:px(it.height),position:M().filter(m=>m.comp_id===a.p_comp).reduce((x,m)=>Math.max(x,m.position||0),0)+1,source:src,created_at:now()};
  try{ lw3cTable('appraisal_media','insert',row,[],false); }catch(e){ return bad(e.message); }   // guard_appraisal_media still checks it
  M().push(row); fsMediaHook(row); save(); return has(row,false); }
function lw3cTable(table,op,payload,rows,single){
  if(offline()) throw new Error('Failed to fetch');
  if(!isAgentMe()){ if(op==='select') return {data:single?undefined:[],error:single?{message:'not found'}:null}; if(!(S&&S.user)) throw new Error('permission denied for table '+table); if(op==='insert') throw new Error('new row violates row-level security policy for table "'+table+'"'); return {data:[],error:null}; }
  if(table==='storage_alerts'&&op==='select') slWatchCheck();   // 054: the daily job's check (pg_cron on live), as if it had run this morning
  const list=Array.isArray(payload)?payload:[payload];
  // the API's row limit (max rows, 1,000 on the project; localStorage mockRowCap sets a smaller one for a test): a read of
  // market_sales gives back at most that many rows, with no error, as PostgREST does
  if(op==='select'&&table==='market_sales'&&!single){ const cap=+localStorage.getItem('mockRowCap')||1000; if(rows.length>cap) return {data:JSON.parse(JSON.stringify(rows.slice(0,cap))),error:null}; }
  if(['appraisal_reports','appraisal_buyer_checks','appraisal_drafts','tim_reviews','appraisal_snapshots','appraisal_versions','appraisal_mail','appraisal_events','appraisal_vendor_plans','appraisal_doc_opens','appraisal_priorities','std_documents','std_document_versions','appraisal_doc_mail','sale_corrections','property_notes','storage_alerts','storage_watch_settings','sale_removals','for_sale_homes','copy_alerts','named_shares','appraisal_withdrawals','appraisal_share_mail'].includes(table)&&op!=='select') throw new Error('permission denied for table '+table);   // 035, 036: written only by doc-prefill or the agent functions
  // 036 guard_appraisal_asset: in its own appraisal's folder for its role, in storage in the right bucket (type and size from storage),
  // a photo or a video up to 150 MB, a video's still frame a photo in the same folder; never updated; nothing once sent
  if(table==='appraisal_assets'){
    if(op==='update') throw new Error('permission denied for table appraisal_assets');
    if(op==='delete') rows.forEach(r=>{ if(avSent(r.appraisal_id)) throw new Error(SENT_MSG); });
    if(op==='insert') list.forEach(n=>{ if(avSent(n.appraisal_id)) throw new Error(SENT_MSG);
      if(!['header','intro'].includes(n.role)||!['image','video'].includes(n.kind)||(n.role==='intro'&&n.kind!=='video')) throw new Error('new row for relation "appraisal_assets" violates check constraint');
      const pre='appraisals/'+n.appraisal_id+'/'+n.role+'/'; if(!String(n.path||'').startsWith(pre)||String(n.path).includes('..')||(n.still_path&&(!String(n.still_path).startsWith(pre)||String(n.still_path).includes('..')))) throw new Error("A file must sit in its own appraisal's folder");
      if((n.kind==='image')!==(n.bucket===AMB)) throw new Error('A photo goes in appraisal-media and a video in appraisal-video');
      if((DB.appraisal_assets||[]).some(m=>m.path===n.path)) throw new Error('duplicate key value violates unique constraint "appraisal_assets_path_key"');
      const o=SO()[n.path]; if(!o||o.bucket!==n.bucket) throw new Error("The file isn't in storage yet. Try again"); n.mime_type=o.mime; n.size_bytes=o.size;
      if(n.kind==='image'&&!AM_MIME.includes(n.mime_type)) throw new Error('Photos must be JPEG, PNG or WebP'); if(n.kind==='video'&&!AV_MIME.includes(n.mime_type)) throw new Error('Videos must be MP4, WebM or MOV'); if(n.kind==='video'&&n.size_bytes>52428800) throw new Error('Videos over 50 MB are refused');
      n.still_mime=null; if(n.still_path){ if(n.kind!=='video') throw new Error('Only a video has a still frame'); const so=SO()[n.still_path]; if(!so||so.bucket!==AMB) throw new Error("The still frame isn't in storage yet. Try again"); if(!AM_MIME.includes(so.mime)) throw new Error('A still frame must be JPEG, PNG or WebP'); n.still_mime=so.mime; } else n.still_path=null;
      n.file_name=n.file_name||''; n.created_by=meEmail(); });
  }
  if(table==='appraisal_comps'){
    if(op==='delete'){ rows.forEach(r=>{ if(avSent(r.appraisal_id)) throw new Error(SENT_MSG); }); DB.appraisal_media=(DB.appraisal_media||[]).filter(m=>!rows.some(r=>r.id===m.comp_id)); return null; }
    if(op==='insert') list.forEach(n=>{ if(avSent(n.appraisal_id)) throw new Error(SENT_MSG); compCheck(n); Object.assign(n,Object.assign(compDefaults(),n)); });
    if(op==='update') rows.forEach(r=>{ if(avSent(r.appraisal_id)) throw new Error(SENT_MSG); if('appraisal_id' in payload&&payload.appraisal_id!==r.appraisal_id) throw new Error('A comparable stays on its own appraisal'); compCheck(Object.assign({},r,payload)); });
  }
  if(table==='appraisal_media'){
    if(op==='delete') rows.forEach(r=>{ if(avSent(r.appraisal_id)) throw new Error(SENT_MSG); });
    if(op==='insert') list.forEach(n=>{ if(avSent(n.appraisal_id)) throw new Error(SENT_MSG); if(n.comp_id&&!(DB.appraisal_comps||[]).some(c=>c.id===n.comp_id&&c.appraisal_id===n.appraisal_id)) throw new Error("That comparable isn't on this appraisal");
      if(!String(n.path||'').startsWith('appraisals/'+n.appraisal_id+'/comps/')||String(n.path).includes('..')) throw new Error("A photo must sit in its own appraisal's folder");
      if((DB.appraisal_media||[]).some(m=>m.path===n.path)) throw new Error('duplicate key value violates unique constraint "appraisal_media_path_key"');
      if(/\.thumb\.jpg$/.test(n.path)) throw new Error("A preview isn't a photo of its own");   // 080
      // 095 appraisal_media_library_once: a Sales library photo (by its library name) once on a comparable. localStorage mockMediaTwin = '1':
      // another tab, in step, files the same library photo a moment before this one
      if(localStorage.getItem('mockMediaTwin')==='1'&&n.comp_id&&/^reinz_/.test(n.file_name||'')&&!(DB.appraisal_media||[]).some(m=>m.comp_id===n.comp_id&&m.file_name===n.file_name)){ const tw=String(n.path).replace(/[^/]+$/,'tab2-'+n.file_name); SO()[tw]=Object.assign({},SO()[n.path]);
        (DB.appraisal_media||=[]).push({id:uid(),appraisal_id:n.appraisal_id,comp_id:n.comp_id,path:tw,file_name:n.file_name,mime_type:'image/jpeg',size_bytes:1000,width:null,height:null,position:n.position||0,cover:false,source:'upload',source_url:null,page_url:null,created_by:meEmail(),created_at:now()}); save(); }
      if(n.comp_id&&/^reinz_[0-9]+_[0-9a-f]+\.jpg$/.test(n.file_name||'')&&(DB.appraisal_media||[]).some(m=>m.comp_id===n.comp_id&&m.file_name===n.file_name)) throw Object.assign(new Error('duplicate key value violates unique constraint "appraisal_media_library_once"'),{code:'23505'});
      const o=SO()[n.path]; if(!o||o.bucket!==AMB) throw new Error("The photo isn't in storage yet. Try again"); n.mime_type=o.mime; n.size_bytes=o.size; if(!AM_MIME.includes(n.mime_type)) throw new Error('Photos must be JPEG, PNG or WebP');
      n.thumb_path=n.thumb_path||null; amThumb(n);
      n.position=n.position||0; n.cover=!!n.cover; n.source=n.source||'upload'; n.file_name=n.file_name||''; n.created_by=meEmail();
      if(!['upload','folder','url','library'].includes(n.source)) throw new Error('new row for relation "appraisal_media" violates check constraint "appraisal_media_source_check"');
      // localStorage mockMediaRefuse = { name, mode, msg }, used once, when a photo of that file name is filed: 'twin' = another tab
      // filed the same photo first and this one is refused; 'lost' = it is filed but the answer is lost; 'plain' = refused, nothing filed
      const kn=JSON.parse(localStorage.getItem('mockMediaRefuse')||'null'); if(kn&&kn.name===n.file_name){ localStorage.removeItem('mockMediaRefuse');
        if(kn.mode!=='plain'){ const row=Object.assign({},n,{id:uid(),created_at:now()}); if(kn.mode==='twin'){ row.path=n.path.replace(/[^\/]+$/,'twin-'+uid()+'.jpg'); SO()[row.path]=Object.assign({},o); }
          (DB.appraisal_media||=[]).push(row); save(); }
        throw new Error(kn.msg||'TypeError: Failed to fetch'); } });
    if(op==='update') rows.forEach(r=>{ if(avSent(r.appraisal_id)) throw new Error(SENT_MSG); if(['appraisal_id','path','mime_type','size_bytes','created_at','page_url'].some(k=>k in payload&&!same(payload[k]??null,r[k]??null))) throw new Error("Where a photo is kept, and what it is, can't change");
      // 080: where a photo came from changes one way only (upload or folder to library); a preview, once filed, stays
      if('source' in payload&&payload.source!==r.source&&!(payload.source==='library'&&['upload','folder'].includes(r.source))) throw new Error("Where a photo is kept, and what it is, can't change");
      if(r.thumb_path&&'thumb_path' in payload&&payload.thumb_path!==r.thumb_path) throw new Error("Where a photo's preview is kept can't change");
      if(!r.thumb_path&&payload.thumb_path) amThumb(Object.assign({},r,payload));
      if(payload.comp_id&&!(DB.appraisal_comps||[]).some(c=>c.id===payload.comp_id&&c.appraisal_id===r.appraisal_id)) throw new Error("That comparable isn't on this appraisal"); });
  }
  // 041 header_clips (guard_header_clip): the file and still in storage (type and size from there), an MP4 and a photo; files never
  // change; the first clip becomes the default; at most one default, never an archived one; a clip an appraisal uses is never deleted
  if(table==='header_clips'){ const HC=()=>(DB.header_clips||=[]);
    // localStorage mockHlInsertFail = a message: filing a clip fails with it (after its files are in storage), as a refused insert would
    if(op==='insert'&&localStorage.getItem('mockHlInsertFail')) throw new Error(localStorage.getItem('mockHlInsertFail'));
    if(op==='insert') list.forEach(n=>{ if(!/^clips\/[A-Za-z0-9._-]{1,200}$/.test(String(n.path||''))) throw new Error('new row for relation "header_clips" violates check constraint "header_clips_path_check"');
      if(n.still_path!=null&&!/^stills\/[A-Za-z0-9._-]{1,200}$/.test(String(n.still_path))) throw new Error('new row for relation "header_clips" violates check constraint "header_clips_still_path_check"');
      if(!String(n.title||'').trim()||String(n.title).length>120) throw new Error('new row for relation "header_clips" violates check constraint "header_clips_title_check"');
      if(n.asset_ref!=null&&!/^\d{1,20}$/.test(String(n.asset_ref))) throw new Error('new row for relation "header_clips" violates check constraint "header_clips_asset_ref_check"');
      if(HC().some(c=>c.path===n.path)) throw new Error('duplicate key value violates unique constraint "header_clips_path_key"');
      const o=SO()[n.path]; if(!o||o.bucket!==HLB_M) throw new Error("The clip isn't in storage yet. Try again"); n.bucket=HLB_M; n.mime_type=o.mime; n.size_bytes=o.size;
      if(n.mime_type!=='video/mp4') throw new Error('Header clips must be MP4 videos'); if(n.size_bytes>52428800) throw new Error('Clips over 50 MB are refused');
      n.still_mime=null; if(n.still_path){ const so=SO()[n.still_path]; if(!so||so.bucket!==HLB_M) throw new Error("The still frame isn't in storage yet. Try again"); if(!AM_MIME.includes(so.mime)) throw new Error('A still frame must be a JPEG, PNG or WebP photo'); n.still_mime=so.mime; } else n.still_path=null;
      n.credit=n.credit||'DunedinNZ'; n.file_name=n.file_name||''; n.sort_order=n.sort_order||0; n.archived_at=n.archived_at||null; n.created_by=meEmail(); n.created_at=now();
      n.is_default=!n.archived_at&&!HC().some(c=>c.is_default); });
    if(op==='update') rows.forEach(r=>{ if(['bucket','path','still_path','mime_type','size_bytes','still_mime','created_by','created_at'].some(k=>k in payload&&!same(payload[k]??null,r[k]??null))) throw new Error("A clip's file never changes. Load it again as a new clip instead");
      const n=Object.assign({},r,payload); if(n.is_default&&n.archived_at) throw new Error('new row for relation "header_clips" violates check constraint "header_clips_check"');
      if(n.is_default&&HC().some(c=>c!==r&&c.is_default)) throw new Error('duplicate key value violates unique constraint "header_clips_one_default"'); });
    if(op==='delete') rows.forEach(r=>{ if(hlUsed(r.id)) throw new Error('This clip is used on an appraisal, so it can be archived but never deleted');
      if(r.is_default&&HC().some(c=>c.id!==r.id&&!c.archived_at)) throw new Error('This is your default header. Choose another default first'); });
  }
  if(table==='suburb_groups'&&(op==='insert'||op==='update')) (op==='insert'?list:rows.map(r=>Object.assign({},r,payload))).forEach(n=>{ if(!String(n.name||'').trim()) throw new Error('new row for relation "suburb_groups" violates check constraint "suburb_groups_name_check"'); if(!Array.isArray(n.suburbs)||!n.suburbs.length||n.suburbs.length>40) throw new Error('new row for relation "suburb_groups" violates check constraint "suburb_groups_suburbs_check"'); if(n.mode!=null&&!['never_mix','case_by_case','one_suburb'].includes(n.mode)) throw new Error('new row for relation "suburb_groups" violates check constraint "suburb_groups_mode_check"'); if(op==='insert'){ n.kind=n.kind||'never_mix'; n.note=n.note||''; n.mode=n.mode||'never_mix'; } });
  // 095 suburb_one_spelling (before insert, or update of the list): a group holds each suburb once, in the one spelling
  if(table==='suburb_groups'&&(op==='insert'||(op==='update'&&'suburbs' in payload))) (op==='insert'?list:[payload]).forEach(n=>{ const got=new Set(); n.suburbs=n.suburbs.map(apOne).filter(x=>{ const k=x.toLowerCase(); if(got.has(k)) return false; got.add(k); return true; }); });
  // 054 market_sales_keep and the comparables' link: Tim's removal sticks; a sale on a sent appraisal is kept; a draft's comparable keeps its own figures
  if(table==='market_sales'&&op==='delete'){ if(rows.some(r=>(DB.appraisal_comps||[]).some(c=>c.sale_id===r.id&&avSent(c.appraisal_id)))) throw new Error('That sale is a comparable on an appraisal you have sent, so it is kept');
    (DB.appraisal_comps||[]).forEach(c=>{ if(rows.some(r=>r.id===c.sale_id)) c.sale_id=null; });
    // 067: on delete set null, after the sale is gone; for_sale_homes_rules then puts the home back on the market and matches it afresh
    DB.market_sales=(DB.market_sales||[]).filter(r=>!rows.includes(r));
    (DB.for_sale_homes||[]).filter(h=>rows.some(r=>r.id===h.sale_id)).forEach(h=>fsWrite(h,{sale_id:null}));
    rows.forEach(r=>(DB.sale_removals||=[]).push({id:uid(),sale_id:r.id,listing_id:r.listing_id||null,addr_key:slAddrKey(r.address,r.suburb),suburb:r.suburb,sold_on:r.sold_on,price:r.price,address:r.address||'',removed_by:meEmail(),removed_at:now(),restored_at:null,restored_by:null})); }
  if(op==='delete'){ DB[table]=(DB[table]||[]).filter(r=>!rows.includes(r)); save(); if(localStorage.getItem('mockLoseReply')==='delete:'+table){ localStorage.removeItem('mockLoseReply'); return {data:null,error:{message:'Failed to fetch'}}; } return {data:null,error:null}; }   // mockLoseReply = 'delete:<table>': deleted, but the answer is lost (once)
  return null; }
function compDefaults(){ return {position:0,shown:true,status:'sold',suburb:'',price:null,sold_on:null,listed_on:null,method:'',days_to_sell:null,bedrooms:null,bathrooms:null,living_areas:null,floor_m2:null,land_m2:null,cv:null,agency:'',sold_by_tim:false,ad_text:'',ad_hidden:false,compare_text:'',compare_ticked:false,compare_step:null,compare_lifted:[],compare_held:[],for_sale_id:null,sold_seen_at:null,private_note:'',ring:null,distance_m:null,source:'tim',source_ref:null,source_url:null,gathered_at:null,photo_hints:[],created_by:meEmail()}; }
// the checks on appraisal_comps (the table's own checks and guard_appraisal_comp's wording guard)
function compCheck(n){ const ck=c=>{ throw new Error('new row for relation "appraisal_comps" violates check constraint "appraisal_comps_'+c+'_check"'); };
  if(String(n.address||'').trim().length<3||String(n.address).length>300) ck('address'); if(n.status!=null&&!['sold','listed','context'].includes(n.status)) ck('status');
  if(n.price!=null&&!(Number.isInteger(n.price)&&n.price>0)) ck('price'); if(n.ring!=null&&!['suburb','750m','1500m','further'].includes(n.ring)) ck('ring');
  if(n.source_url!=null&&!/^https:\/\//.test(n.source_url)) ck('source_url'); if(n.source!=null&&!['reinz','relab','listing','tim','other'].includes(n.source)) ck('source');
  // 042: living areas 0 to 9, a whole number, or not known
  if(n.living_areas!=null&&!(Number.isInteger(n.living_areas)&&n.living_areas>=0&&n.living_areas<=9)) ck('living_areas');
  // 065: days on the market, a whole number from 0 to 3650, or empty (worked out from the listing date)
  if(n.days_on_market!=null&&!(Number.isInteger(n.days_on_market)&&n.days_on_market>=0&&n.days_on_market<=3650)) ck('days_on_market');
  // 066: where their home sits, -3 to 3 or not set; the two chip lists never empty (null), at most 24 items and 2,000 characters in all
  if(n.compare_step!=null&&!(Number.isInteger(n.compare_step)&&n.compare_step>=-3&&n.compare_step<=3)) ck('compare_step');
  ['compare_lifted','compare_held'].forEach(k=>{ if(!(k in n)) return; const v=n[k]; if(v==null) throw new Error('null value in column "'+k+'" of relation "appraisal_comps" violates not-null constraint');
    if(!Array.isArray(v)||v.some(x=>typeof x!=='string')) throw new Error('malformed array literal'); if(v.length>24||v.join('').length>2000) ck(k); });
  if(String(n.compare_text||'').length>4000) ck('compare_text'); if(String(n.ad_text||'').length>8000) ck('ad_text'); if(String(n.private_note||'').length>4000) ck('private_note');
  const w=apprWording([n.compare_text||'',n.method||'']); if(w) throw new Error(w); }
// localStorage mockNoLink = part of a path: no link is given for a file whose path holds it, as when it isn't in storage any more.
// mockLinkAt = '1': each link carries the time it was made (#at=), for a test of how old the links a page uses are
const noLink=p=>{ const x=localStorage.getItem('mockNoLink'); return !!x&&String(p).includes(x); };
const linkOf=p=>{ const bl=(window.__repoBlobs||{})[p]; return (bl?URL.createObjectURL(bl):PNG1)+(localStorage.getItem('mockLinkAt')==='1'?'#at='+Date.now():''); };
function apprBucket(){ return {
  upload:(p,blob,o)=>{ logCall('up:'+AMB+':'+p); if(offline()) return netFail(); if(!isAgentMe()) return bad('new row violates row-level security policy');
    const f=String(p).split('/'); if(f[0]!=='appraisals'||!((f[2]==='comps'&&f.length>=5)||(['header','intro','site'].includes(f[2])&&f.length>=4&&(DB.appraisal_views||[]).some(v=>v.id===f[1]&&v.status!=='sent')))) return bad('new row violates row-level security policy');   // 036: header/ and intro/ too, of an appraisal that exists and isn't sent; 037: site/ (Tim's picture as it was at Send)
    if(SO()[p]) return Promise.resolve({data:null,error:{message:'The resource already exists',statusCode:'409'}});
    const mime=(o&&o.contentType)||blob.type; if(!AM_MIME.includes(mime)) return bad('mime type '+mime+' is not supported'); if(blob.size>15728640) return bad('The object exceeded the maximum allowed size');
    SO()[p]={size:blob.size,mime,bucket:AMB}; (window.__repoBlobs||={})[p]=blob; save(); return ok({path:p}); },
  createSignedUrl:p=>{ if(offline()) return netFail(); if(!isAgentMe()||!SO()[p]||noLink(p)) return bad('Object not found'); return ok({signedUrl:linkOf(p)}); },
  createSignedUrls:(ps)=>{ if(offline()) return netFail(); if(!isAgentMe()) return ok((ps||[]).map(p=>({path:p,signedUrl:null,error:'Object not found'}))); return ok((ps||[]).map(p=>SO()[p]&&!noLink(p)?{path:p,signedUrl:linkOf(p),error:null}:{path:p,signedUrl:null,error:'Object not found'})); },
  // 080: a photo read back to make its preview. The bytes are held on this page only: a photo a test only listed in storage has none
  download:p=>{ logCall('down:'+AMB+':'+p); if(offline()) return netFail(); const bl=(window.__repoBlobs||{})[p]; return isAgentMe()&&SO()[p]&&bl?ok(bl):bad('Object not found'); },
  remove:(ps)=>{ if(offline()) return netFail(); if(!isAgentMe()) return ok([]); const gone=(ps||[]).filter(p=>{ const f=String(p).split('/'); return SO()[p]&&SO()[p].bucket===AMB&&!avSent(f[1]); }); gone.forEach(p=>{ delete SO()[p]; }); save(); return ok(gone.map(name=>({name}))); },
  // 037: Storage's copy (read the source, add the destination, under the same policies as an upload)
  copy:(from,to)=>apCopy(AMB,from,to) }; }
function apCopy(bucket,from,to){ logCall('copy:'+bucket+':'+to); if(offline()||localStorage.getItem('mockCopyFail')==='1') return netFail();   // mockCopyFail = '1': the copy fails, as with the signal dropping if(!isAgentMe()) return bad('new row violates row-level security policy');
  const o=SO()[from]; if(!o||(o.bucket||'property-files')!==bucket) return bad('Object not found'); const f=String(to).split('/');
  if(f[0]!=='appraisals'||!(DB.appraisal_views||[]).some(v=>v.id===f[1]&&v.status!=='sent')||!['comps','header','intro'].includes(f[2])||(bucket===AVB&&f[2]==='comps')) return bad('new row violates row-level security policy');
  if(SO()[to]) return Promise.resolve({data:null,error:{message:'The resource already exists',statusCode:'409'}});
  SO()[to]=Object.assign({},o); const bl=(window.__repoBlobs||{})[from]; if(bl) window.__repoBlobs[to]=bl; save(); return ok({path:to}); }
// the pack readers (appraisal_pack_text, _num, _date, _url, _ts)
const pkText=(v,max)=>{ if(v==null) return null; if(!['string','number','boolean'].includes(typeof v)) return null; const s=String(v).replace(/\r\n/g,'\n').replace(/[\x01-\x08\x0b\x0c\x0e-\x1f\x7f]/g,'').trim().slice(0,max); return s||null; };
const pkNum=(v,lo,hi,what)=>{ if(v==null) return null; let x; if(typeof v==='number') x=v; else if(typeof v==='string'){ const s=v.replace(/[$,\s]/g,''); if(!s) return null; if(!/^-?[0-9]+(\.[0-9]+)?$/.test(s)) throw new Error(what+' must be a number'); x=+s; } else throw new Error(what+' must be a number'); if(x<lo||x>hi) throw new Error(what+' is out of range'); return x; };
const pkInt=(v,lo,hi,what)=>{ const x=pkNum(v,lo,hi,what); return x==null?null:Math.round(x); };
// 042 appraisal_pack_int: a whole number, refused when it has a fraction
const pkWhole=(v,lo,hi,what)=>{ const x=pkNum(v,lo,hi,what); if(x!=null&&x!==Math.trunc(x)) throw new Error(what+' must be a whole number'); return x; };
const pkDec=(v,lo,hi,what)=>{ const x=pkNum(v,lo,hi,what); return x==null?null:Math.round(x*10)/10; };
const pkDate=(v,what)=>{ let s=pkText(v,40); if(s==null) return null; if(/^\d{4}-\d{2}$/.test(s)) s+='-01'; if(!/^\d{4}-\d{2}-\d{2}$/.test(s)) throw new Error(what+' must be a date written YYYY-MM-DD'); const d=new Date(s+'T00:00:00Z'); if(isNaN(d)||d.toISOString().slice(0,10)!==s) throw new Error(what+' must be a real date'); return s; };
const pkUrl=v=>{ const u=pkText(v,2000); return u&&/^https:\/\/\S+$/.test(u)&&u.length<=1000?u:null; };
const pkTs=v=>{ const s=pkText(v,60); if(s==null) return null; const d=new Date(s); if(isNaN(d)) throw new Error('gathered_at must be a date and time'); return d.toISOString(); };
const SRCS=['reinz','relab','listing','tim','other'];
function lw3cRpc(name,a,me){ if(offline()) return bad('Failed to fetch');
  try{ const l=JSON.parse(localStorage.getItem('mockLw3cCalls')||'[]'); l.push({name,a}); localStorage.setItem('mockLw3cCalls',JSON.stringify(l)); }catch(_){}
  if(!isAgentMe()) return bad('Agent only');
  const CP=()=>(DB.appraisal_comps||=[]), ws=s=>String(s||'').replace(/\s+/g,' ');
  // 041: one default at a time, never archived; archive or bring back (the default never archived; brought back with no default: it)
  if(name==='agent_header_clip_default'){ const HC=(DB.header_clips||=[]), c=HC.find(x=>x.id===a.p_id); if(!c) return bad("That clip isn't in your library"); if(c.archived_at) return bad("An archived clip can't be the default. Bring it back first");
    HC.forEach(x=>{ x.is_default=x.id===c.id; }); save(); return ok({id:c.id,is_default:true}); }
  if(name==='agent_header_clip_archive'){ const HC=(DB.header_clips||=[]), c=HC.find(x=>x.id===a.p_id); if(typeof a.p_archived!=='boolean') return bad('Say whether to archive it'); if(!c) return bad("That clip isn't in your library");
    if(a.p_archived&&c.is_default) return bad('This is your default header. Choose another default first');
    c.archived_at=a.p_archived?(c.archived_at||now()):null; if(!a.p_archived&&!HC.some(x=>x.is_default)) c.is_default=true; save(); return ok({id:c.id,archived_at:c.archived_at,is_default:!!c.is_default}); }
  // 040: Tim's "Leave out of appraisals" switch on one sale, and the list he sets it from (every stored sale, newest first, with
  // whether it is a home, the area it counts in, that area's past-year median of homes, and low: a home under half that median)
  if(name==='agent_market_sale_leave_out'){ const r=(DB.market_sales||[]).find(x=>x.id===a.p_id); if(typeof a.p_left_out!=='boolean') return bad('Say whether to leave it out'); if(!r) return bad('That sale isn\'t stored');
    Object.assign(r,{left_out:a.p_left_out,left_out_by:me.email,left_out_at:now()}); save(); return ok({id:r.id,left_out:r.left_out,left_out_by:r.left_out_by,left_out_at:r.left_out_at}); }
  // 064: every area's months through the reader (market_report_months), by area then month
  if(name==='agent_market_report_months') return ok([...new Set((DB.market_months||[]).map(m=>m.area))].sort((x,y)=>x<y?-1:x>y?1:0).flatMap(ar=>mktReportMonths(ar)));
  if(name==='agent_market_sales_review'){ const {from,to}=apPastYear(), cmp=(x,y)=>x<y?-1:x>y?1:0;
    const R=slRead('tim'), P=R.filter(r=>r.sold_on>=from&&r.sold_on<=to&&r.counts), key=x=>apOne(x).toLowerCase();   // 054: through the one reader
    const L=P.map(r=>{ const subs=apJoined(r.suburb), want=new Set(subs.map(x=>x.toLowerCase()));
      const pr=P.filter(x=>!x.left_out&&x.home&&want.has(key(x.suburb))).map(x=>+x.price).sort((p,q)=>p-q);
      const med=pr.length?(pr.length%2?pr[(pr.length-1)/2]:(pr[pr.length/2-1]+pr[pr.length/2])/2):null;
      return {id:r.id,suburb:r.suburb,sold_on:r.sold_on,price:r.price,address:r.address||'',property_type:r.property_type||'',source:r.source||'reinz',home:r.home,left_out:!!r.left_out,left_out_by:r.left_out_by||null,left_out_at:r.left_out_at||null,
        area:subs.length<2?subs[0]:subs.slice(0,-1).join(', ')+' and '+subs[subs.length-1],median:med==null?null:Math.round(med),low:med!=null&&r.home&&+r.price<med/2,
        same_as_left_out:!r.source_ref&&!r.left_out&&P.some(x=>x.left_out&&key(x.suburb)===key(r.suburb)&&x.sold_on===r.sold_on)}; });
    return ok({stored:(DB.market_sales||[]).filter(x=>!x.from_comps||x.past_year_in).length,from,to,sales:L.sort((x,y)=>-cmp(x.sold_on,y.sold_on)||cmp(x.address,y.address)||(x.price-y.price)||cmp(String(x.id),String(y.id)))}); }
  // 035: Tim's ticks on a report's reading, recorded once, only of items the reading holds
  if(name==='agent_report_imported'){ const r=(DB.appraisal_reports||[]).find(x=>x.id===a.p_report); if(!r) return bad('Report not found'); if(avSent(r.appraisal_id)) return bad(SENT_MSG); if(r.imported_at) return bad('What you ticked from this report is already recorded');
    const cs=a.p_comps||[], ms=a.p_months||[]; if(cs.some(x=>!(r.result.comps||[]).some(e=>e.id===x))) return bad("That comparable isn't in this report's reading"); if(ms.some(x=>!(r.result.market||[]).some(e=>e.id===x))) return bad("That month isn't in this report's reading");
    Object.assign(r,{imported:{comps:cs.slice(),months:ms.slice()},imported_by:me.email,imported_at:now()}); save(); return ok({id:r.id,comps:cs.length,months:ms.length}); }
  // 036: Tim's Google reviews (agent_reviews_import and agent_review_tick), the same rules as the database
  const RV=()=>(DB.tim_reviews||=[]), NAME_OK=/^\p{L}[\p{L}'-]{0,29}\.?( \p{L}\.?)?$/u;
  if(name==='agent_reviews_import'){ const pk=a.p_pack; if(!pk||typeof pk!=='object'||pk.format!=='mre.reviews/1') return bad("That isn't a reviews pack (format mre.reviews/1)");
    if(pkText(pk.profile,100)!=='Tim McGuire') return bad('Only reviews from the "Tim McGuire" Google profile are imported, never the "McGuire" one');
    if((pkText(pk.source,20)||'google').toLowerCase()!=='google') return bad('Only Google reviews are imported');
    if(!Array.isArray(pk.reviews)) return bad('The pack has no list of reviews'); if(pk.reviews.length>500) return bad('At most 500 reviews in one pack');
    let dAt; try{ dAt=pkTs(pk.gathered_at)||now(); }catch(e){ return bad(e.message); }
    let added=0, updated=0, same_=0, removed=0; const skipped=[], seen=[]; const today=new Date(Date.now()+864e5).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
    pk.reviews.forEach((rv,i)=>{ try{ if(!rv||typeof rv!=='object'||Array.isArray(rv)) throw new Error('not a review');
      const nm=String(pkText(rv.reviewer,60)||'').replace(/\s+/g,' '); if(!nm) throw new Error('no reviewer'); if(!NAME_OK.test(nm)) throw new Error('the reviewer must be a first name or an initial only');
      const rt=pkNum(rv.rating,1,5,'rating'); if(rt==null||rt!==Math.round(rt)) throw new Error('rating must be a whole number of stars, 1 to 5');
      const dt=pkDate(rv.date,'date'); if(!dt) throw new Error('no date'); if(dt>today) throw new Error('the date is in the future');
      const body=pkText(rv.text,4000)||'', url=pkUrl(rv.link); if(rv.link!=null&&pkText(rv.link,2000)&&!url) throw new Error('the link must start with https://');
      const ref=pkText(rv.ref,400)||url||(nm.toLowerCase()+'|'+dt); if(seen.includes(ref)) throw new Error('the same review is in the pack twice'); seen.push(ref);
      const at=pkTs(rv.gathered_at)||dAt; let ex=RV().find(x=>x.ref===ref)||(url?RV().find(x=>x.url===url):null);
      if(ex){ seen.push(ex.ref); if(ex.body!==body||ex.rating!==rt||ex.reviewed_on!==dt||ex.removed_at){ Object.assign(ex,{body,rating:rt,reviewed_on:dt,reviewer:nm,url:url||ex.url,removed_at:null,ticked:false,ticked_at:null,ticked_by:null,gathered_at:at,updated_at:now()}); updated++; } else { ex.gathered_at=at; if(url) ex.url=url; same_++; } }
      else { RV().push({id:uid(),source:'google',profile:'Tim McGuire',ref,reviewer:nm,rating:rt,reviewed_on:dt,body,url,ticked:false,ticked_at:null,ticked_by:null,removed_at:null,gathered_at:at,imported_at:now(),updated_at:now()}); added++; }
    }catch(e){ skipped.push({n:i+1,why:e.message}); } });
    if(String(pk.complete)==='true'&&!skipped.length) RV().forEach(x=>{ if(!x.removed_at&&!seen.includes(x.ref)){ Object.assign(x,{removed_at:now(),ticked:false,ticked_at:null,ticked_by:null,updated_at:now()}); removed++; } });
    save(); return ok({added,updated,unchanged:same_,removed,skipped}); }
  if(name==='agent_review_tick'){ const r=RV().find(x=>x.id===a.p_id); if(!r) return bad('Review not found');
    if(a.p_on){ if(r.removed_at) return bad("This review is no longer on your Google profile, so it can't be shown"); const w=apprWording([r.body]); if(w) return bad("This review mentions a fee or 'as is', so it can't be shown on an appraisal"); }
    Object.assign(r,{ticked:!!a.p_on,ticked_at:a.p_on?now():null,ticked_by:a.p_on?me.email:null,updated_at:now()}); save(); return ok({id:r.id,ticked:r.ticked}); }
  if(name==='agent_comps_order'){ const ids=a.p_ids||[], mine=CP().filter(c=>c.appraisal_id===a.p_appraisal);
    if(new Set(ids).size!==ids.length||ids.length!==mine.length||ids.some(i=>!mine.some(c=>c.id===i))) return bad('The list must hold each comparable of this appraisal once');
    if(avSent(a.p_appraisal)) return bad(SENT_MSG); let n=0; ids.forEach((i,k)=>{ const c=mine.find(x=>x.id===i); if(c.position!==k+1){ c.position=k+1; c.updated_at=now(); n++; } }); save(); return ok(n); }
  if(name==='agent_comps_import'){ const av=(DB.appraisal_views||[]).find(v=>v.id===a.p_appraisal); if(!av) return bad('Appraisal not found'); if(av.status==='sent') return bad(SENT_MSG);
    const pk=a.p_pack; if(!pk||typeof pk!=='object'||Array.isArray(pk)||pk.format!=='mre.comps/1') return bad("That isn't a comparables pack (format mre.comps/1)");
    if(JSON.stringify(pk).length>1000000) return bad('That pack is too big to import at once'); if(!Array.isArray(pk.comps)) return bad('The pack has no list of comparables'); if(pk.comps.length>60) return bad('At most 60 comparables in one pack');
    let dSrc, dAt; try{ dSrc=(pkText(pk.source,20)||'reinz').toLowerCase(); dAt=pkTs(pk.gathered_at)||now(); }catch(e){ return bad(e.message); } if(!SRCS.includes(dSrc)) return bad('Unknown source '+dSrc);
    let added=0, updated=0, kept=0, nextpos=Math.max(0,...CP().filter(c=>c.appraisal_id===av.id).map(c=>c.position||0)); const skipped=[], notes=[];
    pk.comps.forEach((c,ix)=>{ const i=ix+1; try{
      if(!c||typeof c!=='object'||Array.isArray(c)) throw new Error('not a comparable');
      const addr=ws(pkText(c.address,400)||''); if(addr.length<3) throw new Error('no address'); if(addr.length>300) throw new Error('the address is too long');
      const st=(pkText(c.status,20)||'sold').toLowerCase(); if(!['sold','listed','context'].includes(st)) throw new Error('status must be sold, listed or context');
      const src=(pkText(c.source,20)||dSrc).toLowerCase(); if(!SRCS.includes(src)) throw new Error('unknown source '+src);
      const ref=pkText(c.ref,200), ring=pkText(c.ring,20); if(ring!=null&&!['suburb','750m','1500m','further'].includes(ring)) throw new Error('ring must be suburb, 750m, 1500m or further');
      const x={suburb:pkText(c.suburb,100),price:pkInt(c.price,1,999999999,'price'),sold_on:pkDate(c.sold_on,'sold_on'),listed_on:pkDate(c.listed_on,'listed_on'),method:pkText(c.method,100),days_to_sell:pkInt(c.days_to_sell,0,3650,'days_to_sell'),
        bedrooms:pkInt(c.bedrooms,0,50,'bedrooms'),bathrooms:pkDec(c.bathrooms,0,50,'bathrooms'),living_areas:pkWhole(c.living_areas,0,9,'living_areas'),floor_m2:pkDec(c.floor_m2,0.1,99999,'floor_m2'),land_m2:pkDec(c.land_m2,0.1,99999999,'land_m2'),cv:pkInt(c.cv,1,999999999,'cv'),
        agency:pkText(c.agency,150),sold_by_tim:String(c.sold_by_tim).toLowerCase()==='true',ad_text:pkText(c.ad_text,8000),ring,distance_m:pkInt(c.distance_m,0,1000000,'distance_m'),url:pkUrl(c.url),gathered_at:pkTs(c.gathered_at)||dAt};
      let ctext=pkText(c.compare_text,4000); if(ctext!=null){ const w=apprWording(ctext); if(w){ notes.push({n:i,note:'How it compares was left out: '+w}); ctext=null; } }
      if(x.method!=null){ const w=apprWording(x.method); if(w){ notes.push({n:i,note:'The method was left out: '+w}); x.method=null; } }
      const hints=Array.isArray(c.photos)?c.photos.slice(0,30).filter(h=>h&&typeof h==='object'&&!Array.isArray(h)&&(pkText(h.file,200)!=null||pkUrl(h.url)!=null)).map(h=>{ const o={}; const f=(pkText(h.file,200)||'').replace(/^.*[/\\]/,''); if(f) o.file=f; const u=pkUrl(h.url); if(u) o.url=u; return o; }):[];
      let ex=ref?CP().find(r=>r.appraisal_id===av.id&&r.source===src&&r.source_ref===ref):null;
      if(!ex) ex=CP().filter(r=>r.appraisal_id===av.id&&(r.source_ref==null||ref==null)&&(ws(r.address).toLowerCase()===addr.toLowerCase()||window.APPR.addrSame(r.address,addr))).sort((p,q)=>p.position-q.position)[0]||null;
      if(ex){ if(ex.compare_ticked&&ctext!=null&&ctext!==ex.compare_text) kept++;
        const n=Object.assign({},ex,{status:ex.status==='context'?'context':st}); ['suburb','price','sold_on','listed_on','method','days_to_sell','bedrooms','bathrooms','living_areas','floor_m2','land_m2','cv','agency','ad_text','ring','distance_m'].forEach(k=>{ if(x[k]!=null) n[k]=x[k]; });
        n.sold_by_tim=ex.sold_by_tim||x.sold_by_tim; if(!ex.compare_ticked&&ctext!=null) n.compare_text=ctext; n.source=src; if(ref) n.source_ref=ref; if(x.url) n.source_url=x.url; n.gathered_at=x.gathered_at;
        const hs=(ex.photo_hints||[]).slice(); hints.forEach(h=>{ if(!hs.some(e=>same(e,h))) hs.push(h); }); n.photo_hints=hs;
        compCheck(n); const old_=JSON.parse(JSON.stringify(ex)); Object.assign(ex,n,{updated_at:now()}); slCompHook(ex,old_); updated++; }
      else { const n=Object.assign(compDefaults(),{id:uid(),appraisal_id:av.id,position:++nextpos,status:st,address:addr,suburb:x.suburb||'',price:x.price,sold_on:x.sold_on,listed_on:x.listed_on,method:x.method||'',days_to_sell:x.days_to_sell,bedrooms:x.bedrooms,bathrooms:x.bathrooms,living_areas:x.living_areas,floor_m2:x.floor_m2,land_m2:x.land_m2,cv:x.cv,agency:x.agency||'',sold_by_tim:x.sold_by_tim,ad_text:x.ad_text||'',compare_text:ctext||'',compare_ticked:false,ring:x.ring,distance_m:x.distance_m,source:src,source_ref:ref,source_url:x.url,gathered_at:x.gathered_at,photo_hints:hints,created_at:now(),updated_at:now()});
        compCheck(n); slCompHook(n,null); CP().push(n); added++; }
    }catch(e){ skipped.push({n:i,why:e.message}); } });
    save(); return ok({added,updated,kept_ticked:kept,skipped,notes}); }
  if(name==='agent_market_import'){ const pk=a.p_pack; if(!pk||typeof pk!=='object'||Array.isArray(pk)||pk.format!=='mre.market/1') return bad("That isn't a market pack (format mre.market/1)");
    const MS=(pk.months==null?[]:pk.months), SS=(pk.sales==null?[]:pk.sales); if(!Array.isArray(MS)||!Array.isArray(SS)) return bad('months and sales must be lists'); if(MS.length>400||SS.length>5000) return bad('At most 400 months and 5,000 sales in one pack');
    let dAt; try{ dAt=pkTs(pk.gathered_at)||now(); }catch(e){ return bad(e.message); } const dUrl=pkUrl(pk.url); const MM=()=>(DB.market_months||=[]), MSL=()=>(DB.market_sales||=[]); let ma=0, mu=0, sa=0, su=0; const skipped=[];
    MS.forEach((m,ix)=>{ try{ if(!m||typeof m!=='object'||Array.isArray(m)) throw new Error('not a month'); const area=ws(pkText(m.area,100)||'').trim(); if(!area) throw new Error('no area');
      const d=pkDate(m.month,'month'); if(!d) throw new Error('no month'); const mon=d.slice(0,8)+'01';
      const x={median:pkInt(m.median,1,999999999,'median'),lq:pkInt(m.lower_quartile,1,999999999,'lower_quartile'),uq:pkInt(m.upper_quartile,1,999999999,'upper_quartile'),sales:pkInt(m.sales,0,1000000,'sales'),days:pkInt(m.days_to_sell,0,3650,'days_to_sell')};
      if(x.lq!=null&&x.median!=null&&x.lq>x.median) throw new Error('the lower quartile is above the median'); if(x.uq!=null&&x.median!=null&&x.uq<x.median) throw new Error('the upper quartile is below the median');
      const bands=Array.isArray(m.bands)?m.bands.slice(0,40).map(b=>{ if(!b||typeof b!=='object'||Array.isArray(b)) throw new Error('a price band must have from, to and count'); const o={}; const f=pkInt(b.from,0,999999999,"a band's from"), t=pkInt(b.to,0,999999999,"a band's to"); if(f!=null) o.from=f; if(t!=null) o.to=t; o.count=pkInt(b.count,0,1000000,"a band's count")||0; return o; }):[];
      const at=pkTs(m.gathered_at)||dAt, ex=MM().find(r=>r.area===area&&r.month===mon);
      if(ex){ if(at>=ex.gathered_at){ if(x.median!=null) ex.median=x.median; if(x.lq!=null) ex.lower_quartile=x.lq; if(x.uq!=null) ex.upper_quartile=x.uq; if(x.sales!=null) ex.sales=x.sales; if(x.days!=null) ex.days_to_sell=x.days; if(bands.length) ex.bands=bands; ex.source_url=pkUrl(m.url)||dUrl||ex.source_url; ex.gathered_at=at; ex.updated_at=now(); mu++; } }
      else { MM().push({id:uid(),area,month:mon,median:x.median,lower_quartile:x.lq,upper_quartile:x.uq,sales:x.sales,days_to_sell:x.days,bands,source:'reinz',source_url:pkUrl(m.url)||dUrl,gathered_at:at,updated_at:now()}); ma++; }
    }catch(e){ skipped.push({n:ix+1,what:'month',why:e.message}); } });
    // 054: each sale filed by slFile, as agent_sales_import files one: a stored sale's suburb, address (once it has one) and date never change
    const chg=[]; SS.forEach((s,ix)=>{ try{ if(!s||typeof s!=='object'||Array.isArray(s)) throw new Error('not a sale'); const sub=ws(pkText(s.suburb,100)||'').trim(), dt=pkDate(s.sold_on,'sold_on'), pr=pkInt(s.price,1,999999999,'price');
      if(!sub||!dt||pr==null) throw new Error('a sale needs its suburb, sold_on and price'); const s2=Object.assign({},s); delete s2.source;
      const res=slFile(s2,'reinz',pkTs(s.gathered_at)||dAt,null,'import'); if(res.added) sa++; else { su++; if(res.changed) chg.push(res.id); }
    }catch(e){ skipped.push({n:ix+1,what:'sale',why:e.message}); } }); if(chg.length) slSync(chg);
    save(); return ok({months_added:ma,months_updated:mu,sales_added:sa,sales_updated:su,skipped}); }
  return bad('unknown rpc '+name); }
// ── migration 037 (LW3 phase E): sending an appraisal to the vendor, mirroring the database functions ──
// agent_appraisal_send builds the frozen copy as a whitelist (appraisal_snapshot_build), marks the appraisal sent and queues the email;
// the vendor reads the newest copy sent to them (vendor_appraisal_read), proceeds, saves a plan; Tim makes an updated version.
// localStorage mockApCalls: every call, for the tests. Decided (Tim, 28 November 2026, open question 7): someone Tim sets aside (former)
// loses access at once, even with an open Questions before we meet, as appraisal_vendor_ok does.
const AP_RPCS=['agent_appraisal_send','agent_appraisal_new_version','agent_appraisal_events_seen','agent_appraisal_mail_unstick','vendor_appraisals_mine','vendor_appraisal_read','appraisal_vendor_can_read','vendor_appraisal_proceed','vendor_appraisal_plan_save','appraisal_event_mine',
  'vendor_appraisal_ask_update','agent_appraisal_seal_check','agent_appraisal_expiry_done','vendor_appraisal_doc_open','vendor_priorities_read','vendor_priorities_save','vendor_priorities_finish','agent_priorities_corner','agent_priorities_show','agent_priorities_seen','agent_priorities_people','agent_priorities_together_read','agent_priorities_in_person_save','agent_priorities_in_person_finish','agent_std_doc_add','agent_std_doc_version','agent_std_doc_rename','agent_std_doc_archive',
  'vendor_appraisal_share','agent_appraisal_share','vendor_appraisal_shares','appraisal_share_stop','vendor_appraisal_change_ask','agent_named_shares_file','agent_appraisal_shares_open','share_mail_mine','agent_share_mail_unstick','agent_appraisal_withdraw'];   // 092
// the seal (appraisal_seal_of): the mock's own canonical text (sorted keys) and its SHA-256; the same idea as the database's jsonb text
const apCanon=v=>Array.isArray(v)?'['+v.map(apCanon).join(',')+']':v&&typeof v==='object'?'{'+Object.keys(v).sort().map(k=>JSON.stringify(k)+':'+apCanon(v[k])).join(',')+'}':JSON.stringify(v===undefined?null:v);
const apSealText=(ver,at,content,files,recipients,sent_by)=>apCanon({format:'mre.appraisal-seal/1',version:ver,sealed_at:at,content,files,recipients,sent_by});
const apSealOf=(...a)=>window.SIGN.sha256Hex(apSealText(...a));
// appraisal_expires_at: three months on the UTC calendar, clamped to the month's end as Postgres does
const apPlus3=t=>{ const s=new Date(t), y=s.getUTCFullYear(), m=s.getUTCMonth()+3, last=new Date(Date.UTC(y,m+1,0)).getUTCDate(); const e=new Date(s.getTime()); e.setUTCFullYear(y,m,Math.min(s.getUTCDate(),last)); return e; };
// 074 appraisal_ends_at: a copy with valid_until in its content goes out of date at midnight in New Zealand as the next day starts; one without keeps the three months
const apNzDay=t=>new Date(t).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'}), apDayOn=(d,n)=>new Date(Date.parse(d+'T00:00:00Z')+n*864e5).toISOString().slice(0,10);
const apYearOn=d=>{ const [y,m,x]=d.split('-').map(Number), last=new Date(Date.UTC(y+1,m,0)).getUTCDate(); return new Date(Date.UTC(y+1,m-1,Math.min(x,last))).toISOString().slice(0,10); };
const apEnds=s=>{ const v=(s.content||{}).valid_until; if(!/^\d{4}-\d{2}-\d{2}$/.test(String(v||''))) return apPlus3(s.sealed_at); const n=apDayOn(v,1); for(const h of [11,12]){ const t=Date.parse(v+'T'+h+':00:00Z'); if(apNzDay(t)===n) return new Date(t); } };
const AP_TABLES=['appraisal_snapshots','appraisal_versions','appraisal_mail','appraisal_events','appraisal_vendor_plans'];
const APS=()=>(DB.appraisal_snapshots||=[]), APV=()=>(DB.appraisal_versions||=[]), APM=()=>(DB.appraisal_mail||=[]), APE=()=>(DB.appraisal_events||=[]), APP=()=>(DB.appraisal_vendor_plans||=[]);
// appraisal_contact_problem(): a link, phone number or email, Tim's own phone and email taken out first
function apContact(t){ const s=String(t||'').replace(/(\+\s?64[\s().-]*|\b0)27[\s().-]*562[\s().-]*7207/g,' ').replace(/tim@mcguire\.co\.nz|hello@timmcguire\.co\.nz/gi,' ');
  return /(https?:\/\/|www\.)\S+/i.test(s)||/\]\([^)]*\)/.test(s)||/(\+\s?64|\b0)[\s().-]*\d([\s().-]*\d){5,10}\b/.test(s)||/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]/.test(s); }
const apStrings=v=>{ const out=[]; const w=x=>{ if(typeof x==='string') out.push(x); else if(x&&typeof x==='object') Object.values(x).forEach(w); }; w(v); return out; };
const apChain=id=>{ const s=APS().find(x=>x.id===id); if(s) return s.chain_id; const v=APV().find(x=>x.appraisal_id===id); return v?v.chain_id:id; };
const apEmail=()=>String((S&&S.user&&S.user.email)||'').toLowerCase();
// 092: the seller's rule for any email (appraisal_owner_ok) apart from whether the copy is withdrawn; the shares, the withdrawals, the
// one signed exception, and who may read (appraisal_reader_ok), as migrations/092_appraisal_sharing.sql has them
const NSH=()=>(DB.named_shares||=[]), APW=()=>(DB.appraisal_withdrawals||=[]), ASM=()=>(DB.appraisal_share_mail||=[]);
const apWithdrawn=s=>APW().some(w=>w.chain_id===s.chain_id&&s.version<=w.up_to_version);
const apPermaM=s=>'https://packages.dunnerstunner.co.nz/onboarding/?appraisal='+s.chain_id+'&v='+s.version;
function apSignedOk(s){ const em=apEmail(); return !!(S&&S.user&&em)&&apOwnerOk(s,em)&&(DB.agreements||[]).some(g=>g.property_id===s.property_id&&['sent','parked','signed','countersigned','ended'].includes(g.status)&&(g.config||{}).appr!=='pending'&&(g.config||{}).apprUrl===apPermaM(s)
  &&(DB.agreement_people||[]).some(p=>p.agreement_id===g.id&&p.signed_at&&(String(p.email||'').toLowerCase()===em||p.user_id===S.user.id)
    &&!APW().some(w=>w.chain_id===s.chain_id&&w.up_to_version>=s.version&&Date.parse(w.withdrawn_at)<Date.parse(p.signed_at)))); }   // signed before it was withdrawn
const nsLive=n=>!n.stopped_at&&Date.parse(n.expires_at)>Date.now();
function apShareOf(s,closed,email){ const em=String(email||apEmail()).toLowerCase(); if(!em||(!email&&!(S&&S.user))) return null; if(!closed&&apWithdrawn(s)) return null;
  return NSH().slice().sort((x,y)=>Date.parse(y.expires_at)-Date.parse(x.expires_at)).find(n=>n.kind==='appraisal'&&n.copies.includes(s.id)&&n.person_email===em&&nsLive(n)&&apOwnerOk(s,n.shared_by_email)&&!PP().some(x=>x.property_id===n.property_id&&x.role==='former'&&String(x.email||'').toLowerCase()===em))||null; }
// named_share_opens: the newest version this person can open now, through any live share of theirs, and until when
const nsOpens=(n,max)=>{ for(const s of APS().filter(s=>s.chain_id===n.subject_id&&(max==null||s.version<=max)).sort((x,y)=>y.version-x.version)){ const o=apShareOf(s,false,n.person_email); if(o) return {version:s.version,until:nsUntil(o)}; } return null; };
const apReaderOk=s=>apVendorOk(s)||apSignedOk(s)||!!apShareOf(s);
const nsUntil=n=>apNzDay(Date.parse(n.expires_at)-1000), nzMid=d=>{ for(const h of [11,12]){ const t=Date.parse(apDayOn(d,-1)+'T'+h+':00:00Z'); if(apNzDay(t)===d) return new Date(t).toISOString(); } };
const nsMail=(kind,s,o)=>{ const m=Object.assign({id:uid(),kind,snapshot_id:s.id,share_id:null,withdrawal_id:null,to_email:'',to_name:'',body:'',by_name:'',status:'queued',error:null,sent_at:null,made_by:apEmail(),made_at:now()},o); ASM().push(m); return m.id; };
const apEvent=(s,kind,actor,detail,quiet)=>{ const id=APE().length+1; APE().push({id,snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,kind,actor,at:now(),detail,notified_at:quiet?now():null,seen_at:quiet?now():null,seen_by:quiet?actor:null}); return id; };
const nsWho=(n,o)=>Object.assign({share_id:n.id,name:n.person_name,as:n.person_as,by:n.shared_by_name},o||{});
// named_share_file: into People once, by email first, beside the seller; never a marketing consent
function nsFile(n){ const cid=personLink('named_share',n.id,n.property_id,n.person_name,null,n.person_email,null,true,n.person_as==='Lawyer'?'solicitor':'other',true); if(!cid) return; const p=CT().find(x=>x.id===cid); if(p&&n.person_firm&&!p.organisation_name) p.organisation_name=n.person_firm;
  const pp=PP().find(x=>x.property_id===n.property_id&&String(x.email||'').toLowerCase()===n.shared_by_email), sl=pp&&PLK().find(l=>l.source==='property_people'&&l.source_id===pp.id), R=(DB.crm_relationships||=[]);
  if(sl&&sl.contact_id!==cid&&!R.some(r=>[r.from_contact_id,r.to_contact_id].sort().join()===[sl.contact_id,cid].sort().join())) R.push({id:uid(),from_contact_id:sl.contact_id,to_contact_id:cid,relationship:{Lawyer:'lawyer',Family:'family'}[n.person_as]||'other',started_on:now().slice(0,10),ended_on:null}); n.filed_at=now(); }
// named_share_make
function nsMake(s,seller,a,agent){ const nm=String(a.p_name||'').replace(/\s+/g,' ').trim(), em=String(a.p_email||'').trim().toLowerCase(), fm=String(a.p_firm||'').replace(/\s+/g,' ').trim(), nt=String(a.p_note||'').trim(), sel=seller.toLowerCase(), link=/(https?:|www\.)/i;
  if(nm.length<2||nm.length>120) return bad('Add their full name'); if(/[<>@\\/]/.test(nm)||link.test(nm)) return bad('Type just their name'); if(/\s(and|&)\s|&/i.test(nm)) return bad('One person at a time: share with each of them separately');
  if(em.length>254||!/^[^@\s<>",;:\\]+@[^@\s<>",;:\\]+\.[^@\s<>",;:\\]+$/.test(em)) return bad('Check their email address'); if(!['Lawyer','Accountant','Family','Trustee','Other adviser'].includes(a.p_as)) return bad('Choose who they are');
  if(fm.length>120||/[<>@]/.test(fm)||link.test(fm)) return bad('Type just the firm\'s name'); if(nt.length>500) return bad('Keep the note under 500 characters'); if(link.test(nt)) return bad('Leave web links out of the note');
  if(['tim@mcguire.co.nz','hello@timmcguire.co.nz'].includes(em)||(DB.agents||[]).some(x=>String(x.email||'').toLowerCase()===em)||String((siteRow()||{}).email||'').toLowerCase()===em) return bad('That\'s Tim\'s own email. He has this already');
  if(em===sel||APS().some(x=>x.chain_id===s.chain_id&&(x.recipients||[]).some(r=>String(r.email).toLowerCase()===em))||PP().some(x=>x.property_id===s.property_id&&String(x.email||'').trim().toLowerCase()===em)||(DB.prelistings||[]).some(l=>l.property_id===s.property_id&&String(l.contact_email||'').trim().toLowerCase()===em))
    return bad('That email belongs to an owner here, so there\'s no need to share it with them. Text Tim if they can\'t open it');
  const all=NSH().filter(n=>n.kind==='appraisal'&&n.subject_id===s.chain_id); let old=apShareOf(s,false,em);
  if(old) return bad(old.person_name+' can already open this, until '+new Date(nsUntil(old)+'T00:00:00Z').toLocaleDateString('en-NZ',{day:'numeric',month:'long',timeZone:'UTC'}));
  // this seller's own live share of another copy: this copy goes on it, for another 30 days. Another owner's is left alone
  old=all.filter(n=>n.person_email===em&&nsLive(n)&&n.shared_by_email===sel).sort((x,y)=>Date.parse(y.expires_at)-Date.parse(x.expires_at))[0]||null;
  if(new Set(all.filter(n=>nsLive(n)&&n.person_email!==em).map(n=>n.person_email)).size>=6) return bad('This is already shared with 6 people. Stop one before sharing with another'); if(!old&&all.length>=20) return bad('This has been shared as many times as it can be. Get in touch with Tim');
  const me=apEmail(); if(!agent&&new Set(APE().filter(e=>e.kind==='shared'&&e.actor===me&&Date.parse(e.at)>Date.now()-864e5&&!(old&&e.detail.share_id===old.id)).map(e=>e.detail.share_id)).size>=5) return bad('You can share with 5 people in a day. Try again tomorrow, or ask Tim to share it for you');
  const r=(s.recipients||[]).find(x=>String(x.email).toLowerCase()===sel)||{}, by=String(r.name||'').trim()||sel.split('@')[0];
  const ends=nzMid(apDayOn(apNzDay(Date.now()),31)); if(old){ old.copies=old.copies.concat(s.id); if(Date.parse(ends)>Date.parse(old.expires_at)) old.expires_at=ends; }
  const n=old||{id:uid(),kind:'appraisal',subject_id:s.chain_id,copies:[s.id],property_id:s.property_id,person_name:nm,person_email:em,person_as:a.p_as,person_firm:fm,note:nt,shared_by_email:sel,shared_by_name:by,made_by:me,created_at:now(),expires_at:ends,stopped_at:null,stopped_by:null,filed_at:null}; if(!old) NSH().push(n);
  const ids=[nsMail('share',s,{share_id:n.id,to_email:em,to_name:n.person_name,body:nt,by_name:by}),nsMail('share_note',s,{share_id:n.id,to_email:sel,to_name:by,by_name:by})];
  const ev=apEvent(s,'shared',me,{version:s.version,share_id:n.id,name:n.person_name,as:n.person_as,firm:n.person_firm,by},agent); if(localStorage.getItem('mockShareBusy')!=='1') nsFile(n);  // mockShareBusy: the person's record is in use, so they aren't in People yet
  save(); return ok({share_id:n.id,mail_ids:ids,event_id:agent?null:ev,until:nsUntil(n)}); }
const apVendorOk=s=>!!(S&&S.user)&&apOwnerOk(s,apEmail())&&!apWithdrawn(s);
function apOwnerOk(s,email){ const em=String(email||'').toLowerCase(); if(!s||!em) return false; if(!(s.recipients||[]).some(r=>String(r.email).toLowerCase()===em)) return false; const p=PT().find(x=>x.id===s.property_id)||{};
  return PP().some(x=>x.property_id===s.property_id&&['owner','contact'].includes(x.role||'owner')&&x.email&&x.email.toLowerCase()===em)
    ||((DB.prelistings||[]).some(l=>l.property_id===s.property_id&&l.status!=='closed'&&(!p.cycle_at||l.created_at>=p.cycle_at)&&String(l.contact_email||'').toLowerCase()===em)
      &&!PP().some(x=>x.property_id===s.property_id&&x.role==='former'&&x.email&&x.email.toLowerCase()===em)); }   // Tim, 28 Nov: someone set aside loses access at once
const apNewest=chain=>APS().filter(s=>s.chain_id===chain&&apVendorOk(s)).sort((x,y)=>y.version-x.version)[0]||null;
const UUIDX=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// appraisal_section_clean(): each section rebuilt from the keys its type draws; lines kept as strings, or {text, ticked: true}
const apS=v=>typeof v==='string'?v:undefined, apN=v=>typeof v==='number'?v:undefined, apB=v=>typeof v==='boolean'?v:undefined;
const apLines=v=>Array.isArray(v)?v.filter(x=>typeof x==='string'||(x&&typeof x==='object'&&!Array.isArray(x)&&x.ticked===true&&typeof x.text==='string')).map(x=>typeof x==='string'?x:x.text):[];
// ap_lines_opt: a list the renderer has its own default for (column headings) stays missing when the section has none
const apLinesOpt=v=>Array.isArray(v)?apLines(v):undefined;
// ap_rows: string cells kept, numbers written out, anything else blanked (the columns stay in line)
const apRows=v=>Array.isArray(v)?v.filter(Array.isArray).map(r=>r.map(c=>typeof c==='string'?c:typeof c==='number'?String(c):'')):[];
const apObjs=(v,f)=>Array.isArray(v)?v.filter(x=>x&&typeof x==='object'&&!Array.isArray(x)).map(f):[];
const apStripU=o=>{ if(Array.isArray(o)) return o.map(apStripU); if(o&&typeof o==='object'){ const r={}; Object.entries(o).forEach(([k,v])=>{ if(v!==undefined&&v!==null) r[k]=apStripU(v); }); return r; } return o; };
function apSecClean(s){ if(!s||typeof s!=='object'||Array.isArray(s)) return null; const t=s.type; let o;
  if(['heading','note','byline'].includes(t)) o={text:apS(s.text)}; else if(t==='para') o={text:apS(s.text),cls:apS(s.cls)}; else if(t==='list') o={items:apLines(s.items),ordered:apB(s.ordered)};
  else if(t==='table'||t==='methods') o={head:apLinesOpt(s.head),rows:apRows(s.rows)}; else if(t==='ranges') o={head:apLinesOpt(s.head)}; else if(t==='method') o={}; else if(t==='opinion') o={head:apLinesOpt(s.head),table:apB(s.table),wording:apS(s.wording)};
  else if(t==='pvideo'){ const id=typeof s.id==='string'?s.id:s.id!=null?String(s.id):'';
    if(s.provider==='youtube'&&/^[A-Za-z0-9_-]{11}$/.test(id)) o={stage:apN(s.stage),provider:'youtube',id}; else if(s.provider==='vimeo'&&/^[0-9]{6,12}$/.test(id)) o={stage:apN(s.stage),provider:'vimeo',id,hash:/^[0-9a-f]{6,20}$/.test(String(s.hash||''))?String(s.hash):undefined}; else return null; }
  else if(t==='wave'||t==='campaign') o={title:apS(s.title),subtitle:apS(s.subtitle),marker:apN(s.marker),markerLabel:apS(s.markerLabel),trickle:apS(s.trickle),tail:apS(s.tail),caption:apS(s.caption),bars:apObjs(s.bars,b=>({label:apS(b.label),pct:apN(b.pct)}))};
  else if(t==='methodcards') o={rec:apS(s.rec),items:apObjs(s.items,m=>({key:apS(m.key),name:apS(m.name),how:apS(m.how),suits:apS(m.suits),know:apS(m.know)}))};
  else if(t==='plans') o={included:apS(s.included),items:apObjs(s.items,p=>({key:apS(p.key),name:apS(p.name),price:apN(p.price),tagline:apS(p.tagline),items:apLines(p.items),rec:apB(p.rec)}))};
  else if(t==='panel') o={title:apS(s.title),items:apLines(s.items)};
  else if(t==='header') o={stage:apN(s.stage),src:apS(s.src),asset:apS(s.asset),clip:apS(s.clip),url:/^https:\/\/[^\s"'<>]+$/.test(s.url||'')?s.url:undefined,kind:apS(s.kind),credit:apS(s.credit),focus:s.focus&&typeof s.focus==='object'?{x:apN(s.focus.x),y:apN(s.focus.y)}:undefined,zoom:apN(s.zoom),bright:apN(s.bright),speed:apN(s.speed)};
  else if(t==='intro') o={stage:apN(s.stage),asset:apS(s.asset)}; else if(t==='heard') o={stage:apN(s.stage),items:apLines(s.items)};
  else if(t==='home') o={stage:apN(s.stage),label:apS(s.label),photos:apLines(s.photos),details:(Array.isArray(s.details)?s.details:[]).filter(d=>Array.isArray(d)&&typeof d[0]==='string'&&typeof d[1]==='string').map(d=>[d[0],d[1]]),
    ad:s.ad&&typeof s.ad==='object'&&!Array.isArray(s.ad)&&(s.ad.ticked===undefined||s.ad.ticked===true)?{title:apS(s.ad.title),paras:apLines(s.ad.paras)}:undefined};
  else if(t==='buyers') o={stage:apN(s.stage),text:apS(s.text),tags:apLines(s.tags),   // 085: the plan's own keys, only when the section has its people
    people:Array.isArray(s.people)?apObjs(s.people,b=>typeof b.name==='string'&&b.name.trim()?{name:b.name,who:apS(b.who),uses:apObjs(b.uses,u=>typeof u.space==='string'&&typeof u.use==='string'&&u.use.trim()?{space:u.space,use:u.use}:null).filter(Boolean)}:null).filter(Boolean):undefined,summary:apS(s.summary),vision:apS(s.vision)}; else if(t==='reviews') o={stage:apN(s.stage),max:apN(s.max)};
  // 047: Before you sell: each item's vendor fields only; an item without what to do is left out
  else if(t==='prep') o={items:(Array.isArray(s.items)?s.items:[]).filter(q=>q&&typeof q==='object'&&!Array.isArray(q)&&typeof q.what==='string'&&q.what.trim()).map(q=>{ const r={what:q.what}; ['why','cost','who'].forEach(k=>{ if(typeof q[k]==='string') r[k]=q[k]; }); r.tag=q.tag==='plan'?'plan':'rec'; return r; })};
  // 049 ap_docs_items: the database's rule (APPR.docsItems is the shared drawing's copy; a test compares them)
  else if(t==='docs') o={items:apDocsItems(s.items)};
  // 050: the closing panel's four words and its start date
  else if(t==='closer') o={heading:apS(s.heading),feeBlurb:apS(s.feeBlurb),button:apS(s.button),signoff:apS(s.signoff),start:typeof s.start==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(s.start)?s.start:undefined}; else return null;
  return apStripU(Object.assign({type:t},o)); }
// 049 ap_docs_items: each item's id, kind, title (1 to 120, a standard one's own when blank) and what it points to; 20 at most; no
// repeats; none: the standard four; the REA guides put back on top
const AP_DOC_STD={rea_agency:'REA Agency Agreement Guide',rea_sale:'REA Sale and Purchase Agreement Guide',sample_agreement:'Sample agency agreement',packages:'Marketing packages'};
function apDocsItems(list){ if(!Array.isArray(list)) return ['rea_agency','rea_sale','sample_agreement','packages'].map(k=>({id:k,kind:'std',std:k,title:AP_DOC_STD[k]}));
  const o=[], ids=[]; for(const it of list){ if(o.length>=20) break; if(!it||typeof it!=='object'||Array.isArray(it)) continue; const ttl=typeof it.title==='string'?it.title.replace(/\s+/g,' ').trim():''; if(ttl.length>120) continue; let one=null;
    if(it.kind==='std'&&typeof it.std==='string'&&AP_DOC_STD[it.std]) one={id:it.std,kind:'std',std:it.std,title:ttl||AP_DOC_STD[it.std]};
    else if(it.kind==='file'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(String(it.doc||''))&&ttl) one={id:'d-'+it.doc,kind:'file',doc:it.doc,title:ttl};
    else if(it.kind==='lib'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(String(it.lib||''))&&ttl) one={id:'g-'+it.lib,kind:'lib',lib:it.lib,title:ttl};   // 051
    else if(it.kind==='link'&&typeof it.url==='string'&&/^https:\/\/[^\s"'<>]+$/.test(it.url)&&it.url.length<=1000&&/^l-[a-z0-9]{4,20}$/.test(String(it.id||''))&&ttl) one={id:it.id,kind:'link',url:it.url,title:ttl};
    if(!one||ids.includes(one.id)) continue; ids.push(one.id); o.push(one); }
  if(!ids.includes('rea_sale')) o.unshift({id:'rea_sale',kind:'std',std:'rea_sale',title:AP_DOC_STD.rea_sale}); if(!ids.includes('rea_agency')) o.unshift({id:'rea_agency',kind:'std',std:'rea_agency',title:AP_DOC_STD.rea_agency}); return o; }
// ap_subject: the "Yours" figures passed at Send, only these keys, a number or a short plain value; the rating valuation only with showCv
const AP_SUBJ=['bedrooms','bathrooms','living_areas','floor_m2','land_m2','year_built','garaging','parking','cv'];
const apSubject=(p,cv)=>{ const o={}; if(p&&typeof p==='object'&&!Array.isArray(p)) Object.entries(p).forEach(([k,v])=>{ if(!AP_SUBJ.includes(k)||(k==='cv'&&!cv)) return;
  if((typeof v==='number'&&isFinite(v)&&v>=0&&v<1e10)||(typeof v==='string'&&v.length>=1&&v.length<=120&&!apContact(v))) o[k]=v; }); return o; };
// ap_site_copy: the copy of Tim's picture made at Send in the appraisal's own folder (appraisals/<id>/site/<folder>-<file>); none: null
const apSiteCopy=(aid,p)=>{ if(!/^(profile|about)\/[A-Za-z0-9._-]{1,80}$/.test(String(p||''))) return null; const n='appraisals/'+aid+'/site/'+String(p).replace(/\//g,'-'); return SO()[n]?n:null; };
// the latest full month in New Zealand, as the database works it out
const apLastMonth=()=>{ const t=new Date(Date.now()).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'}), y=+t.slice(0,4), m=+t.slice(5,7); return m===1?(y-1)+'-12':y+'-'+String(m-1).padStart(2,'0'); };
// 039: the past year as the database works it out: (today NZ - interval '12 months')::date to today NZ, both included
const apPastYear=()=>{ const t=new Date(Date.now()).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'}), y=+t.slice(0,4)-1, m=+t.slice(5,7), d=+t.slice(8,10), last=new Date(Date.UTC(y,m,0)).getUTCDate();
  return {from:y+'-'+String(m).padStart(2,'0')+'-'+String(Math.min(d,last)).padStart(2,'0'),to:t}; };
// 039: the suburb, then every suburb joined with it in a one_suburb group (distinct, case and spaces ignored, first spelling by group
// name then id), alphabetical
// 039 ap_suburb_name: spaces, tabs, line breaks and non-breaking spaces run together as one space, trimmed (those only, as the database)
const apSubName=x=>String(x==null?'':x).replace(/[ \t\n\r\f\v ]+/g,' ').replace(/^ | $/g,'');
// 040 ap_is_home: a blank type is a home; a type naming lifestyle, a section, land, rural, commercial and the like is not
// (064: livestock too, "Livestock - Finishing" and "Livestock" being farms)
const apIsHome=t=>{ const v=apSubName(t).toLowerCase(); return !/(^|[^a-z0-9_])(lifestyle|sections?|land|farmland|farms?|farmlet|livestock|grazing|dairy|horticultur[a-z]*|forestry|orchards?|vineyards?|rural|commercial|industrial|retail|business|hospitality|carparks?|car ?parks?|vacant)($|[^a-z0-9_])/.test(v)&&!/^offices?( (building|block|space|suite|premises))?$/.test(v); };
// ── 064 the market band (mirrors migrations/064_market_spread.sql) ──
// market_spread(area): each month's lower and upper quartile (percentile_cont, rounded half to even as PostgreSQL rounds a double) and
// the 7 fixed price bands, from the library's home sales (Tim's corrected price, date and type; none left out; none filed from a
// comparable unless he counts it). Dunedin (or Dunedin City) only. A month only when it has a stored row for the area, at least 30
// homes, at least half its stored sales, a lower end below the upper end and the stored median inside them.
const MKT_EDGES=[[null,400000],[400000,500000],[500000,600000],[600000,700000],[700000,800000],[800000,1000000],[1000000,null]];
const pgRound=x=>{ const f=Math.floor(x), d=x-f; return d>0.5?f+1:d<0.5?f:(f%2===0?f:f+1); };
const pctCont=(a,p)=>{ const pos=p*(a.length-1), lo=Math.floor(pos), hi=Math.min(a.length-1,lo+1); return a[lo]+(a[hi]-a[lo])*(pos-lo); };
function mktSpread(area){
  if(!['dunedin','dunedin city'].includes(String(area==null?'':area).trim().toLowerCase())) return [];
  const by={}; slRead('prospects').filter(s=>!s.left_out&&s.home&&s.counts&&s.price!=null&&s.sold_on).forEach(s=>{ (by[String(s.sold_on).slice(0,7)+'-01']||=[]).push(+s.price); });
  return Object.keys(by).sort().map(mon=>{ const st=(DB.market_months||[]).find(m=>m.area===area&&String(m.month).slice(0,10)===mon); if(!st) return null;
    const a=by[mon].slice().sort((x,y)=>x-y), n=a.length, lq=pgRound(pctCont(a,0.25)), uq=pgRound(pctCont(a,0.75));
    if(n<30||(st.sales!=null&&n*2<st.sales)||!(lq<uq)||(st.median!=null&&!(lq<=st.median&&st.median<=uq))) return null;
    const bands=MKT_EDGES.map(([f,t])=>{ const b={}; if(f!=null) b.from=f; if(t!=null) b.to=t; b.count=a.filter(p=>(f==null||p>=f)&&(t==null||p<t)).length; return b; });
    return {month:mon,lower_quartile:lq,upper_quartile:uq,bands,homes:n}; }).filter(Boolean); }
// market_report_months(area): THE reader of an area's months: each stored month as the sealing built it (nulls left out), the library's
// quartiles as a pair (spread_from) when the month has not both its own, the library's bands (bands_from) when it has none of its own
function mktReportMonths(area){ const sp=mktSpread(area);
  return (DB.market_months||[]).filter(m=>m.area===area).slice().sort((a,b)=>String(a.month)<String(b.month)?-1:String(a.month)>String(b.month)?1:0).map(m=>{
    const e=sp.find(x=>x.month===String(m.month).slice(0,10)), own=m.lower_quartile!=null&&m.upper_quartile!=null, ownB=(m.bands||[]).length>0;
    const o={area:m.area,month:m.month,median:m.median,lower_quartile:own?m.lower_quartile:e?e.lower_quartile:m.lower_quartile,upper_quartile:own?m.upper_quartile:e?e.upper_quartile:m.upper_quartile,
      sales:m.sales,days_to_sell:m.days_to_sell,bands:!ownB&&e?e.bands:(m.bands||[]),source:m.source,gathered_at:m.gathered_at};
    Object.keys(o).forEach(k=>{ if(o[k]==null) delete o[k]; });
    if(!own&&e) o.spread_from='library'; if(!ownB&&e) o.bands_from='library';
    return JSON.parse(JSON.stringify(o)); }); }
// 095: the one spelling a suburb is filed and found by (report_suburb: St, St. and Saint are Saint); a search as typed, or with every
// "st" or "saint" as "saint" in both ("st clair" finds "Saint Clair")
const apOne=x=>rsSub(apSubName(x)), apStFold=t=>t.replace(/\b(st\.?|saint)\s+/g,'saint ');
const apFinds=(hay,q)=>hay.toLowerCase().includes(q)||(/\b(st\.?|saint)\s/.test(q)&&apStFold(hay.toLowerCase()).includes(apStFold(q)));
const apJoined=sub=>{ const low=x=>apOne(x).toLowerCase(), seen=new Set([low(sub)]), rest=[], cmp=(a,c)=>a<c?-1:a>c?1:0;
  (DB.suburb_groups||[]).filter(g=>g.mode==='one_suburb'&&(g.suburbs||[]).some(x=>low(x)===low(sub))).sort((a,c)=>cmp(String(a.name),String(c.name))||cmp(String(a.id),String(c.id)))
    .forEach(g=>(g.suburbs||[]).forEach(x=>{ const k=low(x); if(k&&!seen.has(k)){ seen.add(k); rest.push(apOne(x)); } }));
  return [apOne(sub)].concat(rest.sort((a,c)=>cmp(low(a),low(c)))); };
// 039 appraisal_suburb_sales(suburb): the past year's sales for the suburb and the suburbs joined with it, newest first (same day:
// address, price, id), drawn fields only, as one value (no row limit); null for a blank suburb
// ── 054 SL1, the Sales library (mirrors migrations/054_sales_library.sql) ──
// One record per sale (market_sales, extended); Tim's corrections and notes on the property (its key: the address in parts by
// APPR.addrParts, as appraisal_addr_parts, "number street|suburb"), never on the sale row; one reader (slRead) that applies them,
// with the Property record, the homes rule and left out; the import (slFile, agent_sales_import), the comparables' link (slCompHook,
// slSync), Tim's screen functions and the storage watch. localStorage mockStorageUse = {"db":bytes,"files":bytes} stands for what the
// project uses; the daily job's check runs whenever Tim's pages read the alerts (as if it had run that morning).
const SL_FIELDS=['address','suburb','sold_on','price','method','bedrooms','bathrooms','living_areas','floor_m2','land_m2','days_to_sell','listing_id','property_type','ad_text'], SL_SALE=['sold_on','price','method','days_to_sell','listing_id','ad_text'];   // 091: ad_text
const slWs=x=>String(x||'').replace(/\s+/g,' '), SLCP=()=>(DB.appraisal_comps||=[]);
const SL_SRCS=['reinz','relab','listing','tim','other'], SLB='sales-library';
const MSL=()=>(DB.market_sales||=[]), SCR=()=>(DB.sale_corrections||=[]), PNT=()=>(DB.property_notes||=[]);
// the property key (054 sales_addr_key and sales_prop_key): "Flat 2, 14" and "Unit B, 14" folded to 2/14 and b/14; a sale's key
// always takes its own suburb; a suburb written at the end without a comma is taken off
const slFold=t=>String(t||'').toLowerCase().replace(/^\s*(flat|unit|apartment|apt)\.?\s*(?=([0-9]+[a-z]?|[a-z])\s*\/)/,'').replace(/^\s*(flat|unit|apartment|apt)\.?\s*([0-9]+[a-z]?|[a-z])\s*,?\s+/,'$2/').replace(/(,|\s)\s*r\.?\s?d\.?\s*[0-9]{1,2}\s*(?=,|$)/g,'').replace(/^(\s*(?:[0-9]+[a-z]?\s*\/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])/,'$1$2');   // 055: a house number's letter with or without a space
const slSubNorm=t=>window.APPR.addrParts('1 x, '+(t||'')).suburb||'';
const slKeyOf=(num,street,sub)=>{ let st=String(street||'').trim(); const sb=String(sub||'').trim(); if(sb&&st.endsWith(' '+sb)) st=st.slice(0,-(sb.length+1)).trim(); if(!st||!sb) return null; return ((num?num+' ':'')+st).trim()+'|'+sb; };
const slAddrKey=(a,s)=>{ let t=slFold(a).replace(/\s+/g,' ').trim(); if(!t) return null; const raw=apSubName(s).toLowerCase(); if(!t.includes(',')&&raw&&t.endsWith(' '+raw)) t=t.slice(0,-(raw.length+1)).trim();
  const p=window.APPR.addrParts(t); let sb=slSubNorm(s); if(!sb) sb=p.suburb||''; return slKeyOf(p.num,p.street,sb); };
const slPropKey=a=>{ const p=window.APPR.addrParts(slFold(a)); return p.known?slKeyOf(p.num,p.street,p.suburb):null; };
const slPk=r=>slAddrKey(r.address,r.suburb)||('sale:'+r.id);
// 054 sales_kind: a home (040's rule), a lifestyle block, a section, or other (Tim, 2 December 2026: every type is collected)
const slKind=t=>{ if(apIsHome(t)) return 'home'; const v=apSubName(t).toLowerCase(), w=re=>new RegExp('(^|[^a-z0-9_])('+re+')($|[^a-z0-9_])').test(v);
  if(w('lifestyle')) return 'lifestyle'; if(w('sections?|bare land|land|vacant')&&!w('farm|farmland|rural|commercial|industrial|retail|grazing|dairy')) return 'section'; return 'other'; };
function slRead(aud,ids){ const tim=aud==='tim', props={};
  PT().slice().sort((x,y)=>(x.created_at<y.created_at?-1:x.created_at>y.created_at?1:String(x.id)<String(y.id)?-1:1)).forEach(p=>{ const k=slPropKey(p.address); if(k&&!props[k]) props[k]=p; });
  return MSL().filter(s=>!ids||ids.includes(s.id)).map(s=>{ const pk=slPk(s), ak=slAddrKey(s.address,s.suburb), ov={};
    // a fact about the sale: its own correction; a fact about the home: the newest made on this sale or an earlier one (Tim, 2 December 2026)
    SCR().filter(c=>!c.cleared_at&&(c.sale_id===s.id||(!c.sale_id&&c.prop_key===pk&&c.sold_on<=s.sold_on))).sort((x,y)=>((!x.sale_id)-(!y.sale_id))||(x.sold_on<y.sold_on?1:x.sold_on>y.sold_on?-1:0)||(x.set_at<y.set_at?1:-1))
      .forEach(c=>{ if(!(c.field in ov)) ov[c.field]={value:c.value,scope:c.sale_id?'sale':'property',from:c.sold_on,own:!!c.sale_id||c.sold_on===s.sold_on,by:c.set_by,at:c.set_at,note:c.note||''}; });
    const g=(f,dflt)=>f in ov?(ov[f].value==null?dflt:ov[f].value):s[f];
    const o={id:s.id,prop_key:pk,property_id:ak&&props[ak]?props[ak].id:null,property_address:ak&&props[ak]?props[ak].address:null,
      address:g('address',''),suburb:g('suburb',s.suburb),sold_on:g('sold_on',s.sold_on),price:g('price',s.price),method:g('method',''),bedrooms:g('bedrooms',null),bathrooms:g('bathrooms',null),living_areas:g('living_areas',null),
      floor_m2:g('floor_m2',null),land_m2:g('land_m2',null),days_to_sell:g('days_to_sell',null),listing_id:g('listing_id',null),property_type:g('property_type',''),
      source:s.source||'reinz',source_ref:s.source_ref||null,gathered_at:s.gathered_at,field_sources:s.field_sources||{},photos:s.photos||[],photos_earlier:!!s.photos_earlier,left_out:!!s.left_out,left_out_by:s.left_out_by||null,left_out_at:s.left_out_at||null,
      from_comps:!!s.from_comps,past_year_in:!!s.past_year_in};
    ['address','method','property_type'].forEach(k=>{ if(o[k]==null) o[k]=''; });
    o.counts=!o.from_comps||o.past_year_in; o.home=apIsHome(o.property_type); o.kind=slKind(o.property_type);
    o.changed_at=[s.updated_at||'',...SCR().filter(c=>c.sale_id===s.id||(!c.sale_id&&c.prop_key===pk&&c.sold_on<=s.sold_on)).map(c=>c.updated_at||c.set_at||'')].sort().pop()||null;
    o.raw=tim?Object.fromEntries(SL_FIELDS.map(k=>[k,s[k]==null?(['address','method','property_type','ad_text'].includes(k)?'':null):s[k]])):{};
    o.corrections=tim?ov:{};
    o.notes=PNT().filter(n=>n.prop_key===pk&&!n.removed_at&&(tim||n.audience==='prospects')).sort((x,y)=>x.created_at<y.created_at?-1:1).map(n=>({id:n.id,body:n.body,audience:n.audience,created_at:n.created_at,updated_at:n.updated_at}));
    return o; }); }
// a correction (054 sales_correct_set): on the property for a fact about the home, on the sale for a fact about the sale; a null clears
function slCorrSet(id,f,v,note,who){ const r=MSL().find(x=>x.id===id); if(!r) throw new Error("That sale isn't stored"); const k=slPk(r), ps=SL_SALE.includes(f);
  const touched=[]; if(f==='suburb'&&typeof v==='string') v=apOne(v).slice(0,100);   // 095: his correction is kept in the one spelling too
  SCR().filter(c=>!c.cleared_at&&c.field===f&&(ps?c.sale_id===r.id:(!c.sale_id&&c.prop_key===k&&c.sold_on===r.sold_on))).forEach(c=>{ c.cleared_at=now(); c.cleared_by=who; c.updated_at=now(); touched.push(c); });
  if(v!==undefined){ const c={id:uid(),updated_at:now(),prop_key:k,sale_id:ps?r.id:null,sold_on:r.sold_on,field:f,value:v,was:r[f]??null,was_source:((r.field_sources||{})[f]||{}).source||r.source||'reinz',was_at:((r.field_sources||{})[f]||{}).at||r.gathered_at,note:String(note||'').slice(0,1000),set_by:who,set_at:now(),cleared_at:null,cleared_by:null};
    SCR().push(c); touched.push(c); }
  // 067 sale_corrections_for_sale (deferred to the end of the save): the sales the cleared and the new correction apply to, matched again on
  // their corrected values
  fsRecheck([...new Set(touched.flatMap(fsCorrSales))]); }
const SL_SAME_DAYS=7, SL_SAME_PRICE_DAYS=90, slDays=(a,b)=>Math.round((Date.parse(String(a).slice(0,10)+'T00:00:00Z')-Date.parse(String(b).slice(0,10)+'T00:00:00Z'))/864e5);   // 062 SL2
// 062 SL2: the same sale under a listing number: dates within 7 days, or the same price and dates within 90 days
const slSameSale=(x,dt,pr)=>{ const d=Math.abs(slDays(x.sold_on,dt)); return d<=SL_SAME_DAYS||(pr!=null&&+x.price===pr&&d<=SL_SAME_PRICE_DAYS); };
// 091: a sale's advert (Tim's correction first), an entry that holds only an advert, and filing one onto the stored sale it belongs to
const slAdvert=id=>{ const c=SCR().filter(x=>x.sale_id===id&&x.field==='ad_text'&&!x.cleared_at).pop(); if(c) return String(c.value??''); const s=MSL().find(x=>x.id===id); return String((s&&s.ad_text)||''); };
const slAdvertOnly=p=>!!p&&typeof p==='object'&&!Array.isArray(p)&&pkText(p.ad_text,8000)!=null&&Object.keys(p).every(k=>['listing_id','ref','address','suburb','sold_on','price','source','gathered_at','ad_text'].includes(k)||p[k]==null||(typeof p[k]==='string'&&!p[k].trim())||(typeof p[k]==='object'&&!Object.keys(p[k]).length));   // a key holding nothing doesn't count
function slFileAdvert(p,src0,at0){ if(!p||typeof p!=='object'||Array.isArray(p)) throw new Error('not a sale'); const ad=pkText(p.ad_text,8000); if(ad==null) throw new Error('there is no advert in it');
  const sub=slWs(pkText(p.suburb,100)||'').trim(), addr=slWs(pkText(p.address,300)||'').trim(), dt=pkDate(p.sold_on,'sold_on'), pr=pkInt(p.price,1,999999999,'price'), lid=pkText(p.listing_id,200), src=(pkText(p.source,20)||src0||'reinz').toLowerCase(); if(!SL_SRCS.includes(src)) throw new Error('unknown source '+src);
  const at=pkTs(p.gathered_at)||at0||now(); let r=lid?MSL().find(x=>x.listing_id===lid)||null:null; const hit=!!r&&(!dt||slSameSale(r,dt,pr)); let L=[];
  if(addr&&sub&&dt&&pr!=null){ const k=slAddrKey(addr,sub); L=MSL().filter(x=>x.sold_on===dt&&+x.price===pr&&(k?slAddrKey(x.address,x.suburb)===k:!slAddrKey(x.address,x.suburb)&&String(x.address).toLowerCase()===addr.toLowerCase()&&apSubName(x.suburb).toLowerCase()===apSubName(sub).toLowerCase())); }
  // the number names one sale, the rest exactly another (not just an earlier sale of the same home): neither is touched
  if(r&&L.length&&!L.includes(r)&&(hit||slAddrKey(r.address,r.suburb)!==slAddrKey(L[0].address,L[0].suburb)||(!slAddrKey(r.address,r.suburb)&&String(r.address).toLowerCase()!==String(L[0].address).toLowerCase()))) return {id:null,changed:false,why:'its listing number is on one stored sale and its address, date and price are another\'s, so its advert was not filed'};
  if(!hit){ if(L.length>1) return {id:null,changed:false,why:'more than one stored sale has that address, date and price, so its advert was not filed'}; r=L[0]||null; }
  if(!r) return {id:null,changed:false,why:'no stored sale has that listing number, or that address, date and price, so its advert was not filed'};
  const f=(r.field_sources||{}).ad_text, prev=(f&&f.at)||(r.ad_text?r.gathered_at:null); if(prev&&at<prev) return {id:r.id,changed:false};
  const chg=(r.ad_text||'')!==ad; r.ad_text=ad; r.field_sources=Object.assign({},r.field_sources,{ad_text:{source:src,at}}); r.updated_at=now(); return {id:r.id,changed:chg}; }
// 095 sales_advert_named: an advert for the sale named by its id, and nothing else about it. True when the words changed
function slAdvertNamed(p,src0,at0,id){ const ad=pkText(p.ad_text,8000); if(ad==null) throw new Error('there is no advert in it'); const src=(pkText(p.source,20)||src0||'reinz').toLowerCase(); if(!SL_SRCS.includes(src)) throw new Error('unknown source '+src);
  const r=MSL().find(x=>x.id===id), at=pkTs(p.gathered_at)||at0||now(), pr=pkInt(p.price,1,999999999,'price'); if(!r) throw new Error("That sale isn't stored"); const k=slAddrKey(slWs(pkText(p.address,300)||'').trim(),slWs(pkText(p.suburb,100)||'').trim()), rk=slAddrKey(r.address,r.suburb);
  if(rk&&k&&k!==rk&&pr!=null&&pr!==+r.price) throw new Error('The address and the price both differ from the sale named, so nothing was changed');
  const f=(r.field_sources||{}).ad_text, prev=(f&&f.at)||(r.ad_text?r.gathered_at:null); if((r.ad_text&&p.blanks_only===true)||(prev&&at<prev)) return false;
  const chg=(r.ad_text||'')!==ad; r.ad_text=ad; r.field_sources=Object.assign({},r.field_sources,{ad_text:{source:src,at}}); r.updated_at=now(); return chg; }
// filing one sale (054 sales_file): 'import' (a field from a gathering at least as new; never the date once set, the suburb, or an
// address already there), 'comp' (fills blanks only), 'tim' (Tim's corrections), 'backfill' (a new sale only)
function slFile(p,src0,at0,id,mode){ mode=mode||'import'; if(!p||typeof p!=='object'||Array.isArray(p)) throw new Error('not a sale');
  const sub=apOne(pkText(p.suburb,100)||'').slice(0,100), dt=pkDate(p.sold_on,'sold_on'), pr=pkInt(p.price,1,999999999,'price'), addr=slWs(pkText(p.address,300)||'').trim(), lid=pkText(p.listing_id,200), ref=pkText(p.ref,200);
  const src=(pkText(p.source,20)||src0||'reinz').toLowerCase(); if(!SL_SRCS.includes(src)) throw new Error('unknown source '+src); const at=pkTs(p.gathered_at)||at0||now();
  const inc={sold_on:dt,price:pr,method:pkText(p.method,100),bedrooms:pkInt(p.bedrooms,0,50,'bedrooms'),bathrooms:pkDec(p.bathrooms,0,50,'bathrooms'),living_areas:pkWhole(p.living_areas,0,9,'living_areas'),
    floor_m2:pkDec(p.floor_m2,0.1,99999,'floor_m2'),land_m2:pkDec(p.land_m2,0.1,99999999,'land_m2'),days_to_sell:pkInt(p.days_to_sell,0,3650,'days_to_sell'),property_type:pkText(p.property_type,60),ad_text:pkText(p.ad_text,8000)};
  Object.keys(inc).forEach(k=>{ if(inc[k]==null) delete inc[k]; });
  const notes=[], ph=[];
  if(Array.isArray(p.photos)) p.photos.map((x,o)=>({x,o})).sort((a,b)=>{ const pa=a.x&&typeof a.x==='object'&&/^\d{1,3}$/.test(String(a.x.position))?+a.x.position:1000, pb=b.x&&typeof b.x==='object'&&/^\d{1,3}$/.test(String(b.x.position))?+b.x.position:1000; return pa-pb||a.o-b.o; }).some(({x})=>{
    const pth=typeof x==='string'?pkText(x,400):(x&&typeof x==='object'?pkText(x.path,400):null);
    if(!pth||!/^sales\/[A-Za-z0-9][A-Za-z0-9._/-]{0,250}$/.test(pth)||pth.includes('..')){ notes.push('a photo path must sit under sales/'); return false; }
    const ob=SO()[pth]; if(!ob||ob.bucket!==SLB){ notes.push("a photo isn't in storage: "+pth); return false; } if(!AM_MIME.includes(ob.mime)){ notes.push("a photo isn't JPEG, PNG or WebP: "+pth); return false; }
    if(ph.some(y=>y.path===pth)) return false; if(ph.length>=10){ notes.push('at most 10 photos: the rest were left out'); return true; } ph.push({path:pth,position:ph.length+1}); return false; });
  const earlier=String(p.photos_earlier).toLowerCase()==='true';
  let r=null, dn=null, moved=false; const bo=!!id&&mode==='import'&&p.blanks_only===true;   // 095: blanks_only fills what is blank and nothing else
  if(id){ r=MSL().find(x=>x.id===id); if(!r) throw new Error("That sale isn't stored"); }
  // 062 SL2: a listing number matches only with no date given or dates within SL_SAME_DAYS (a resale under it is a new sale)
  if(!r&&lid){ r=MSL().find(x=>x.listing_id===lid)||null; if(r&&dt&&!slSameSale(r,dt,pr)) r=null; }
  if(!r&&ref) r=MSL().find(x=>(x.source||'reinz')===src&&x.source_ref===ref)||null;
  if(!r&&sub&&dt){ const k=slAddrKey(addr,sub); const byAt=(a,b)=>(a.created_at||'')<(b.created_at||'')?-1:1;
    if(k) r=MSL().filter(x=>slAddrKey(x.address,x.suburb)===k&&x.sold_on===dt).sort(byAt)[0]||null;
    else if(!addr&&pr!=null) r=MSL().filter(x=>!x.address&&x.sold_on===dt&&+x.price===pr&&apOne(x.suburb).toLowerCase()===sub.toLowerCase()).sort(byAt)[0]||null; }
  const mark=()=>({source:src,at}); let added=false, ch=false, fixed=false, touched=false;
  if(!r){ if(!sub||!dt||pr==null) throw new Error('a sale needs its suburb, sold_on and price');
    const key=slAddrKey(addr,sub);   // 054 sale_removals: a sale Tim removed is never filed again until he lets it back in
    if((DB.sale_removals||[]).some(x=>!x.restored_at&&((lid&&x.listing_id===lid&&slSameSale(x,dt,pr))||(key&&x.addr_key===key&&x.sold_on===dt)||(!key&&!addr&&!x.address&&x.sold_on===dt&&+x.price===pr&&apOne(x.suburb).toLowerCase()===sub.toLowerCase())))) throw new Error("You removed this sale, so it isn't filed again");
    // 062 SL2: another sale already holds this listing number: filed without it, and said so
    let lidIn=lid; if(lid&&MSL().some(x=>x.listing_id===lid)){ notes.push('that listing number is already on another sale, so it was left off this one'); lidIn=null; }
    const fs={}; Object.keys(inc).forEach(k=>{ fs[k]=mark(); }); if(ph.length) fs.photos=mark(); if(addr) fs.address=mark(); fs.suburb=mark(); if(lidIn) fs.listing_id=mark();
    r={id:uid(),suburb:sub,sold_on:dt,price:pr,address:addr,bedrooms:inc.bedrooms??null,bathrooms:inc.bathrooms??null,living_areas:inc.living_areas??null,floor_m2:inc.floor_m2??null,land_m2:inc.land_m2??null,property_type:inc.property_type||'',ad_text:inc.ad_text||'',
      days_to_sell:inc.days_to_sell??null,method:inc.method||'',source:src,source_ref:ref,listing_id:lidIn,gathered_at:at,photos:ph,photos_earlier:earlier&&ph.length>0,field_sources:fs,from_comps:mode!=='import',past_year_in:false,left_out:false,left_out_by:null,left_out_at:null,created_at:now(),updated_at:now()};
    MSL().push(r); const k=slPk(r);
    SCR().forEach(c=>{ if(!c.cleared_at&&c.sale_id&&c.prop_key===k&&c.sold_on===r.sold_on&&!MSL().some(x=>x.id===c.sale_id)) c.sale_id=r.id; });   // filed again: Tim's corrections of that sale again
    added=true; ch=true; }
  else if(mode==='backfill') return {id:r.id,added:false,changed:false,corrected:false,notes};
  else { const fs=Object.assign({},r.field_sources||{}); let rekey=null; const blank=k=>r[k]==null||(['method','property_type','ad_text'].includes(k)&&r[k]==='');
    dn=JSON.parse(JSON.stringify(r)); const pk0=slPk(r);
    if(mode==='import'&&id){   // 095 1b: the sale the run names: its date may move, never onto another stored sale of that home
      const mv=!bo&&dt&&dt!==r.sold_on&&at>=((fs.sold_on&&fs.sold_on.at)||r.gathered_at||''), tk=!r.address&&addr?slAddrKey(addr,r.suburb):slAddrKey(r.address,r.suburb), to=mv?dt:r.sold_on, live=c=>!c.cleared_at;
      if((mv||tk!==slAddrKey(r.address,r.suburb))&&MSL().some(x=>{ if(x.id===r.id) return false; const xk=slAddrKey(x.address,x.suburb); return (tk?xk===tk:!xk&&apOne(x.suburb).toLowerCase()===apOne(r.suburb).toLowerCase()&&+x.price===+r.price)&&(x.sold_on===to||SCR().some(c=>live(c)&&c.sale_id===x.id&&c.field==='sold_on'&&c.value===to)); }))
        throw new Error("Another sale of that home is already held on that date, so nothing was changed on this one");
      if(mv){ const mine=c=>live(c)&&!c.sale_id&&c.prop_key===pk0&&c.sold_on===r.sold_on;
        if(SCR().some(mine)&&MSL().some(x=>x.id!==r.id&&slPk(x)===pk0&&x.sold_on===r.sold_on)) throw new Error("Two sales of that home are held on the old date, with your corrections on it, so nothing was changed on this one");
        moved=true; ch=true; r.sold_on=dt; fs.sold_on=mark(); } }
    Object.keys(inc).filter(k=>k!=='sold_on').forEach(k=>{
      // 095: land of a hectare or more is rounded in REINZ's table: the exact figure held stays when the two agree
      if(mode==='import'&&k==='land_m2'&&r.land_m2!=null&&inc.land_m2>=10000&&inc.land_m2%100===0&&Math.round(r.land_m2/100)*100===inc.land_m2) return;
      if(mode==='import'&&!bo){ const prev=(fs[k]&&fs[k].at)||r.gathered_at; if(at>=prev){ if(!same(r[k]??null,inc[k])){ r[k]=inc[k]; ch=true; } fs[k]=mark(); } }
      else if(blank(k)){ r[k]=inc[k]; fs[k]=mark(); ch=true; } });
    if(!r.address&&addr){ rekey='sale:'+r.id; r.address=addr; fs.address=mark(); ch=true; }
    if(mode==='import'){
      if(!r.listing_id&&lid&&!MSL().some(x=>x.listing_id===lid)){ r.listing_id=lid; fs.listing_id=mark(); ch=true; }
      if(!r.source_ref&&ref&&(r.source||'reinz')===src&&!MSL().some(x=>(x.source||'reinz')===src&&x.source_ref===ref)){ r.source_ref=ref; ch=true; }
      if(ph.length&&(bo?!(r.photos||[]).length:at>=((fs.photos&&fs.photos.at)||r.gathered_at))){ if(!same(r.photos||[],ph)||!!r.photos_earlier!==earlier){ r.photos=ph; r.photos_earlier=earlier; ch=true; } fs.photos=mark(); }
      if(r.from_comps&&src==='reinz'&&!bo){ r.from_comps=false; ch=true; }
      if(id&&Array.isArray(p.looked)) ['bathrooms','photos'].filter(k=>p.looked.includes(k)&&(k==='photos'?!(r.photos||[]).length:r[k]==null)).forEach(k=>{ fs.looked=Object.assign({},fs.looked||{},{[k]:at}); }); }   // 095: looked at, and REINZ has none
    if(ch||!same(fs,r.field_sources||{})){ touched=true; r.field_sources=fs; if(mode==='import'&&!bo&&at>(r.gathered_at||'')) r.gathered_at=at; r.updated_at=now(); }
    if(rekey){ const nk=slPk(r); PNT().forEach(n=>{ if(n.prop_key===rekey) n.prop_key=nk; }); SCR().forEach(c=>{ if(c.prop_key===rekey) c.prop_key=nk; }); }
    // 095 1b: his corrections made on this sale go with it to its new date; one left there by a sale since removed gives way to them
    if(moved){ const nk=slPk(r), live=c=>!c.cleared_at&&c.prop_key===nk, own=SCR().filter(c=>live(c)&&c.sold_on===dn.sold_on&&(c.sale_id===r.id||!c.sale_id));
      SCR().filter(c=>live(c)&&!c.sale_id&&c.sold_on===dt&&own.some(o=>!o.sale_id&&o.field===c.field)).forEach(c=>{ c.cleared_at=now(); c.cleared_by='REINZ moved the date'; c.updated_at=now(); });
      own.forEach(c=>{ c.sold_on=dt; c.updated_at=now(); }); }
    const nk=slPk(r), ik=slAddrKey(addr,sub); if(mode==='import'&&id&&slAddrKey(dn.address,dn.suburb)&&sub&&ik&&ik!==slAddrKey(dn.address,dn.suburb)) notes.push("REINZ now writes this sale's address or suburb another way: it was kept as held");
    if(mode==='import'){ const v=(o,k)=>o[k]==null?(['address','method','property_type'].includes(k)?'':null):o[k];
      dn=['address','sold_on','price','method','property_type','bedrooms','bathrooms','living_areas','floor_m2','land_m2','days_to_sell','listing_id'].filter(k=>!same(v(dn,k),v(r,k))).map(k=>({field:k,from:v(dn,k),to:v(r,k),corrected:SCR().some(c=>!c.cleared_at&&c.field===k&&(c.sale_id===r.id||(!c.sale_id&&c.prop_key===nk&&c.sold_on<=r.sold_on)))}))
        .concat(same(dn.photos||[],r.photos||[])?[]:[{field:'photos',from:(dn.photos||[]).length,to:(r.photos||[]).length,corrected:false}]); } else dn=[]; }
  if(mode==='tim'){ const cur=slRead('tim',[r.id])[0]; Object.keys(inc).filter(k=>k!=='sold_on'&&(added||!Array.isArray(p.correct)||p.correct.includes(k))).forEach(k=>{ if(added||!same(cur[k]??null,inc[k])){ slCorrSet(r.id,k,inc[k],'Typed on a comparable',meEmail()); fixed=true; } }); }
  // 067 market_sales_for_sale: it fires on every write sales_file makes to the row (an insert, or its update, whose SET names the address
  // and listing number), as the database's trigger does: a filed sale marks its home on the For-sale list sold
  if(added) fsSoldHook(r,false); else if(touched) fsSoldHook(r,true);
  return {id:r.id,added,changed:ch,corrected:fixed,notes,fields:dn||[]}; }
// appraisal_comps_a_library: a sold comparable that isn't linked is filed into the library (never linked; it never changes itself); a
// linked one (picked from the library) takes the library's figures; never on a sent appraisal; a removed sale leaves its own figures
let SL_SYNC=false;
const SL_FIGS=['suburb','sold_on','price','method','bedrooms','bathrooms','living_areas','floor_m2','land_m2','days_to_sell','address','status'];
// the comparables' before triggers in name order: 054's library (appraisal_comps_a_library), then 067's For-sale list (appraisal_comps_b_forsale)
function slCompHook(n,old){ slCompHook0(n,old); fsCompHook(n,old); }
function slCompHook0(n,old){ if(avSent(n.appraisal_id)) return;
  n.suburb=apOne(n.suburb).slice(0,100);   // 095: a comparable on a draft shows the one spelling
  if(old&&old.sale_id&&!n.sale_id) return;
  const md=n.source==='tim'?'tim':'comp', figs=!old||SL_FIGS.some(k=>!same(n[k]??null,k==='suburb'?apOne(old[k]):old[k]??null));
  if(!n.sale_id){ if(figs&&n.status==='sold'&&String(n.suburb||'').trim()&&n.sold_on&&n.price!=null){ try{ const pf={address:n.address,suburb:n.suburb,sold_on:n.sold_on,price:n.price,method:n.method||null,bedrooms:n.bedrooms,bathrooms:n.bathrooms,living_areas:n.living_areas,floor_m2:n.floor_m2,land_m2:n.land_m2,days_to_sell:n.days_to_sell,ref:n.source_ref};
      if(old) pf.correct=['price','method','bedrooms','bathrooms','living_areas','floor_m2','land_m2','days_to_sell'].filter(k=>!same(n[k]??null,old[k]??null));   // an edit: only what it changed
      const res=slFile(pf,n.source,n.gathered_at||now(),null,md);
      if(res.corrected) slSync([res.id],n.id); }catch(_){} } return; }
  if(old&&!SL_SYNC&&old.sale_id===n.sale_id&&figs){ const p={}; ['price','method','bedrooms','bathrooms','living_areas','floor_m2','land_m2','days_to_sell'].forEach(k=>{ if(!same(n[k]??null,old[k]??null)&&n[k]!=null&&n[k]!=='') p[k]=n[k]; });
    if(Object.keys(p).length){ try{ const res=slFile(p,n.source,n.gathered_at||now(),n.sale_id,md); if(res.corrected) slSync([n.sale_id],n.id); }catch(_){} } }
  const x=slRead('tim',[n.sale_id])[0]; if(!x) return;
  Object.assign(n,{suburb:String(x.suburb).slice(0,100),price:x.price,sold_on:x.sold_on,days_to_sell:x.days_to_sell,bedrooms:x.bedrooms,bathrooms:x.bathrooms,living_areas:x.living_areas,floor_m2:x.floor_m2,land_m2:x.land_m2});
  if(!apprWording(x.method||'')) n.method=x.method||''; }
function slSync(ids,except){ const was=SL_SYNC; SL_SYNC=true; let k=0; try{ (DB.appraisal_comps||[]).filter(c=>c.sale_id&&ids.includes(c.sale_id)&&c.id!==except&&!avSent(c.appraisal_id)).forEach(c=>{ slCompHook(c,JSON.parse(JSON.stringify(c))); c.updated_at=now(); k++; }); }finally{ SL_SYNC=was; } return k; }
// ── 067: the For-sale list (for_sale_homes), mirroring the database: a listed comparable filed into it (appraisal_comps_b_forsale, after
// the library's hook), a photo recorded on its row by path (appraisal_media_for_sale), a filed sale marking it sold (market_sales_for_sale),
// and Tim's functions. Never in market_sales, so never in the Sales library, medians, market figures or the DwellHub send.
// addr_key is a generated column (sales_addr_key(address, suburb)): worked out on every read, so a seeded or edited row has it too
const FSH=()=>{ const L=(DB.for_sale_homes||=[]); L.forEach(h=>{ h.addr_key=slAddrKey(h.address,h.suburb); if(!Array.isArray(h.offered_for_more)) h.offered_for_more=[]; if(!Array.isArray(h.not_sale_ids)) h.not_sale_ids=[]; }); return L; };
// THE rule for a home's sale (for_sale_sale_fits): its listing number or the same address, sold on or after the listing date (else the
// day it joined the list), not one Tim said isn't this home's (not_sale_ids), and not marked on another row. for_sale_sold_match: the newest.
// The sales are read as Tim's Sales library corrections leave them (for_sale_sales: slRead's corrected address, suburb, date and listing
// number, with the address key of the corrected address and suburb), never as REINZ filed them.
function fsSales(ids){ const raw=Object.fromEntries(MSL().map(s=>[s.id,s]));
  return slRead('tim',ids||null).map(x=>({id:x.id,address:x.address,suburb:x.suburb,addr_key:slAddrKey(x.address,x.suburb),sold_on:x.sold_on,listing_id:x.listing_id||null,created_at:(raw[x.id]||{}).created_at||''})); }
function fsFits(h,s){ const k=slAddrKey(h.address,h.suburb), sk=s.addr_key;
  return !!((s.listing_id&&s.listing_id===h.listing_id)||(sk&&sk===k))&&s.sold_on>=(h.listed_on||fsDay(h.created_at))&&!(h.not_sale_ids||[]).includes(s.id)
    &&!(DB.for_sale_homes||[]).some(o=>o.sale_id===s.id&&o.id!==h.id); }
// Candidates as for_sale_sold_match reads them: from a write to the home (no pSale), every sale as corrected (the SQL also reads the
// sales Tim corrected to its address or listing number); from the market side (pSale: for_sale_sales_recheck), ONLY the sales filed
// under the home's address or listing number as REINZ filed them, plus the sale being checked, so a test sees what the SQL would miss
function fsMatch(h,pSale){ const k=slAddrKey(h.address,h.suburb);
  const ids=pSale?MSL().filter(s=>s.id===pSale||(k&&slAddrKey(s.address,s.suburb)===k)||(h.listing_id&&s.listing_id===h.listing_id)).map(s=>s.id):null;
  if(ids&&!ids.length) return null;
  const c=fsSales(ids).filter(s=>fsFits(h,s)).sort((x,y)=>(x.sold_on<y.sold_on?1:x.sold_on>y.sold_on?-1:0)||(x.created_at<y.created_at?1:x.created_at>y.created_at?-1:0)||(x.id<y.id?1:-1));
  return c.length?c[0].id:null; }
// for_sale_homes_rules (before insert or update): a sold row whose own address, suburb, listing number, listing date or not_sale_ids changed
// is checked against its sale again (as corrected), and loses it when it no longer fits; a sale cleared from a sold row puts it back on the
// market (withdrawn when the home is on the list again, recorded as the list's own doing: field_sources.withdrawn source auto);
// offered_for(_more) only while offered, the sale only while sold; a row for sale whose sale is filed becomes sold
function fsRules(h,old){
  if(old&&old.status==='sold'&&h.status==='sold'&&h.sale_id&&h.sale_id===old.sale_id&&['address','suburb','listing_id','listed_on','not_sale_ids'].some(k=>!same(h[k]??null,old[k]??null))){
    const s=fsSales([h.sale_id])[0]; if(!s||!fsFits(h,s)) h.sale_id=null; }
  if(old&&old.status==='sold'&&h.status==='sold'&&old.sale_id&&!h.sale_id){ h.status=FSH().some(x=>x.id!==h.id&&fsOpen(x)&&x.addr_key===slAddrKey(h.address,h.suburb))?'withdrawn':'for_sale';
    // why: sale_removed when the sale is gone from market_sales (Tim removed it), else no_longer_fits
    if(h.status==='withdrawn') h.field_sources=Object.assign({},h.field_sources||{},{withdrawn:{source:'auto',at:now(),why:MSL().some(s=>s.id===old.sale_id)?'no_longer_fits':'sale_removed'}}); }
  if(h.status!=='offered'){ h.offered_for=null; h.offered_for_more=[]; h.fill_asked_at=null; }   // waiting for Claude only while offered
  if(h.status!=='sold'){ h.sale_id=null; h.sold_marked_at=null; }
  if(h.status==='for_sale'){ const sid=fsMatch(h); if(sid) Object.assign(h,{status:'sold',sale_id:sid,sold_marked_at:now()}); }
  h.addr_key=slAddrKey(h.address,h.suburb); }
// every update of a row, as an UPDATE statement: the open-address and listing-number keys checked (as the unique indexes), then the rules;
// then for_sale_homes_released (after update, when the row let go of a sale): that sale matched again from the market side, so another
// home for sale with its address or listing number takes it at once
function fsWrite(h,patch){ patch=Object.assign({},patch,{suburb:apOne((patch&&'suburb' in patch?patch:h).suburb)});   // 095: the one spelling, whoever writes the row
  const old=JSON.parse(JSON.stringify(h)), n=Object.assign({},h,patch), k=slAddrKey(n.address,n.suburb);
  if(fsOpen(n)&&k&&FSH().some(x=>x.id!==h.id&&fsOpen(x)&&x.addr_key===k)) throw Object.assign(new Error('duplicate key value violates unique constraint "for_sale_homes_open_key"'),{code:'23505'});
  if(n.listing_id&&FSH().some(x=>x.id!==h.id&&x.listing_id===n.listing_id)) throw Object.assign(new Error('duplicate key value violates unique constraint "for_sale_homes_listing_key"'),{code:'23505'});
  Object.assign(h,patch,{updated_at:now()}); fsRules(h,old);
  if(old.sale_id&&h.sale_id!==old.sale_id) fsRecheck([old.sale_id]);
  return h; }
const FS_FIGS=['method','price','listed_on','bedrooms','bathrooms','living_areas','floor_m2','land_m2','cv','agency','ad_text'], FS_TXT=['method','agency','ad_text'];
const fsToday=()=>new Date().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
const fsDay=t=>new Date(t).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
const fsSrc=s=>['relab','reinz','tim'].includes(s)?s:'comp';
const fsOpen=h=>h.status==='offered'||h.status==='for_sale';
const fsBase=p=>String(p).replace(/^.*\//,'');
const fsNorm=(f,v)=>FS_TXT.includes(f)?(v||''):(v??null);
function fsNew(o){ o=Object.assign({},o,{suburb:apOne(o.suburb)}); const k=slAddrKey(o.address,o.suburb);   // 095: the one spelling
  if(k&&FSH().some(h=>fsOpen(h)&&h.addr_key===k)) throw new Error('duplicate key value violates unique constraint "for_sale_homes_open_key"');
  if(o.listing_id&&FSH().some(h=>h.listing_id===o.listing_id)) throw new Error('duplicate key value violates unique constraint "for_sale_homes_listing_key"');
  const h=Object.assign({id:uid(),address:'',suburb:'',listing_id:null,status:'for_sale',offered_for:null,offered_for_more:[],method:'',price:null,listed_on:null,bedrooms:null,bathrooms:null,living_areas:null,floor_m2:null,land_m2:null,cv:null,agency:'',ad_text:'',
    source:'comp',source_ref:null,source_url:null,gathered_at:null,photos:[],field_sources:{},note:'',sale_id:null,sold_marked_at:null,not_sale_ids:[],checked_on:null,fill_asked_at:null,created_at:now(),updated_at:now()},o);
  h.addr_key=k; fsRules(h,null); FSH().push(h); return h; }
const fsPhotoAdd=(h,p)=>{ if((h.photos||[]).length<30&&!(h.photos||[]).some(y=>fsBase(y)===fsBase(p))){ h.photos=(h.photos||[]).concat([p]); h.updated_at=now(); } };
function fsCompHook(n,old){ if(avSent(n.appraisal_id)||n.status!=='listed') return;
  if(!n.for_sale_id){ const k=slAddrKey(n.address,n.suburb); let h=k?FSH().find(x=>fsOpen(x)&&x.addr_key===k):null;
    // each figure marked with the comparable's source: one Tim typed (source tim) is his correction, which a later pack never overwrites
    const src=fsSrc(n.source), mark=()=>Object.assign({source:src,at:n.gathered_at||now()},src==='tim'?{corrected:true}:{});
    if(h){ const p={status:'for_sale'}, fs=Object.assign({},h.field_sources||{}); FS_FIGS.forEach(f=>{ if(fsNorm(f,h[f])===fsNorm(f,null)&&fsNorm(f,n[f])!==fsNorm(f,null)){ p[f]=n[f]; fs[f]=mark(); } });
      if(!h.source_url&&n.source_url) p.source_url=n.source_url; p.field_sources=fs; fsWrite(h,p); }
    else { const fs={}, o={address:n.address,suburb:n.suburb||'',status:'for_sale',source:src,source_ref:n.source_ref||null,source_url:n.source_url||null,gathered_at:n.gathered_at||null};
      FS_FIGS.forEach(f=>{ o[f]=fsNorm(f,n[f]); if(o[f]!==fsNorm(f,null)) fs[f]=mark(); }); o.field_sources=fs; h=fsNew(o); }
    n.for_sale_id=h.id;
    if(old) (DB.appraisal_media||[]).filter(m=>m.comp_id===n.id).sort((a,b)=>(!!b.cover-!!a.cover)||((a.position||0)-(b.position||0))).forEach(m=>fsPhotoAdd(h,m.path));
    return; }
  // a linked home for sale whose figures Tim changed: the list keeps his correction for next time; a changed address or suburb goes to
  // the row too, unless another open row has that address (the row is then left, and the comparable still saves)
  if(old&&old.for_sale_id===n.for_sale_id&&old.status==='listed'){ const h=FSH().find(x=>x.id===n.for_sale_id); if(!h) return; const p={}, fs=Object.assign({},h.field_sources||{}), tim=()=>({source:'tim',at:now(),corrected:true});
    FS_FIGS.forEach(f=>{ if(!same(n[f]??null,old[f]??null)){ p[f]=fsNorm(f,n[f]); fs[f]=tim(); } });
    if(n.address!==old.address||(n.suburb||'')!==(old.suburb||'')){ const k=slAddrKey(n.address,n.suburb);
      if(!fsOpen(h)||!k||!FSH().some(x=>x.id!==h.id&&fsOpen(x)&&x.addr_key===k)){ p.address=n.address; p.suburb=n.suburb||''; if(n.address!==old.address) fs.address=tim(); if((n.suburb||'')!==(old.suburb||'')) fs.suburb=tim(); } }
    if(Object.keys(p).length){ p.field_sources=fs; try{ fsWrite(h,p); }catch(_){ } } } }
function fsMediaHook(m){ if(!m.comp_id) return; const c=(DB.appraisal_comps||[]).find(x=>x.id===m.comp_id&&x.status==='listed'); if(!c||!c.for_sale_id) return; const h=FSH().find(x=>x.id===c.for_sale_id); if(h) fsPhotoAdd(h,m.path); }
// for_sale_sales_recheck, run by market_sales_for_sale (after insert, or an update of its listing number, address, suburb or date) and by
// sale_corrections_for_sale (after a correction is made, replaced or cleared; deferred to the end of the save, so here once the save is
// done): for each sale named, read as corrected, a home this sale marked sold that it no longer fits loses it (the rules put it back on the
// market), then each home for sale (never one only offered) with its listing number or address takes its newest fitting sale. Releases
// first (sold rows before rows for sale), then by id, so a sale moving between homes always reaches the second. A home whose write meets
// a unique key (a race) is skipped and left as it was.
function fsRecheck(ids){ if(!ids||!ids.length) return;
  fsSales(ids).forEach(x=>{
    FSH().filter(h=>(h.status==='for_sale'&&((x.listing_id&&h.listing_id===x.listing_id)||(x.addr_key&&h.addr_key===x.addr_key)))||(h.status==='sold'&&h.sale_id===x.id))
      .sort((p,q)=>((q.status==='sold')-(p.status==='sold'))||(p.id<q.id?-1:1)).forEach(h=>{ try{
        if(h.status==='sold'&&h.sale_id===x.id){ if(!fsFits(h,x)) fsWrite(h,{sale_id:null}); }
        else if(h.status==='for_sale'){ const sid=fsMatch(h,x.id); if(sid) fsWrite(h,{status:'sold',sale_id:sid,sold_marked_at:now()}); } }
        catch(e){ if(e.code!=='23505') throw e; } }); }); }
function fsSoldHook(s){ fsRecheck([s.id]); }
// the sales a correction applies to (sale_corrections_for_sale): its own sale; or, made on the property, every sale of the property from
// that sale on. Only the fields matching reads.
const fsCorrSales=c=>!c||!['address','suburb','sold_on','listing_id'].includes(c.field)?[]:c.sale_id?[c.sale_id]:MSL().filter(s=>slPk(s)===c.prop_key&&s.sold_on>=c.sold_on).map(s=>s.id);
// the photos a row can be copied from: recorded paths still filed (else one of the same file name on a comparable linked to it); only one
// once the listing is over 12 months old: the cover when one of them is, else the first
function fsPhotos(h){ const M=DB.appraisal_media||[], linked=new Set((DB.appraisal_comps||[]).filter(c=>c.for_sale_id===h.id).map(c=>c.id));
  const ps=(h.photos||[]).map(p=>M.some(m=>m.path===p)?p:((M.filter(m=>linked.has(m.comp_id)&&fsBase(m.path)===fsBase(p)).sort((a,b)=>a.created_at<b.created_at?-1:1)[0]||{}).path||null)).filter(Boolean);
  const from=h.listed_on||fsDay(h.created_at), yr=new Date(Date.now()-0); yr.setFullYear(yr.getFullYear()-1);
  if(from>=yr.toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'})) return ps;
  const cover=ps.find(p=>M.some(m=>m.path===p&&m.cover)); return cover?[cover]:ps.slice(0,1); }
function fsJson(h){ const td=fsToday(); let sale=null;
  if(h.sale_id){ const x=slRead('tim',[h.sale_id])[0]; if(x) sale={id:x.id,sold_on:x.sold_on,price:x.price,address:x.address,suburb:x.suburb,source:x.source,from_comps:x.from_comps}; }
  const days=!h.listed_on?null:h.status==='sold'?(sale?Math.max(0,slDays(sale.sold_on,h.listed_on)):null):fsOpen(h)?Math.max(0,slDays(td,h.listed_on)):null;
  const since=[h.listed_on,h.checked_on,fsDay(h.created_at)].filter(Boolean).sort().pop();
  return {id:h.id,address:h.address,suburb:h.suburb,status:h.status,listing_id:h.listing_id,offered_for:h.offered_for,method:h.method,price:h.price,listed_on:h.listed_on,bedrooms:h.bedrooms,bathrooms:h.bathrooms,living_areas:h.living_areas,
    floor_m2:h.floor_m2,land_m2:h.land_m2,cv:h.cv,agency:h.agency,ad_text:h.ad_text,source:h.source,source_url:h.source_url,gathered_at:h.gathered_at,note:h.note,checked_on:h.checked_on,created_at:h.created_at,sold_marked_at:h.sold_marked_at,
    corrected:Object.keys(h.field_sources||{}).filter(k=>(h.field_sources[k]||{}).corrected===true).sort(),days,new:h.status==='offered',withdrawn_by:h.status==='withdrawn'?(((h.field_sources||{}).withdrawn||{}).source||'tim'):null,
    withdrawn_why:h.status==='withdrawn'&&((h.field_sources||{}).withdrawn||{}).source==='auto'?(h.field_sources.withdrawn.why||'sale_removed'):null,
    newer_open:h.status==='withdrawn'&&FSH().some(x=>x.id!==h.id&&fsOpen(x)&&x.addr_key&&x.addr_key===slAddrKey(h.address,h.suburb)),ask:h.status==='for_sale'&&slDays(td,since)>=84,
    // an address Tim typed in, while offered: waiting for Claude to load its details, or not found (with why, naming the source looked on)
    fill:h.status!=='offered'?null:h.fill_asked_at?'waiting':((h.field_sources||{}).fill||{}).not_found===true?'not_found':null,
    fill_why:h.status==='offered'&&!h.fill_asked_at&&((h.field_sources||{}).fill||{}).not_found===true?(h.field_sources.fill.why??null):null,
    // where Claude's run loaded it from, or looked for it (relab | reinz), while offered and no longer waiting
    fill_source:h.status==='offered'&&!h.fill_asked_at?(((h.field_sources||{}).fill||{}).source??null):null,
    appraisals:new Set((DB.appraisal_comps||[]).filter(c=>c.for_sale_id===h.id).map(c=>c.appraisal_id)).size,photos_n:fsPhotos(h).length,sale}; }
const FS_RPCS=['agent_for_sale_list','agent_for_sale_near','agent_comp_from_for_sale','agent_for_sale_save','agent_for_sale_offer','agent_for_sale_needs','agent_comp_for_sale_swap','agent_comp_sold_seen',
  'agent_for_sale_request','agent_for_sale_waiting','agent_for_sale_fill','agent_for_sale_remove'];
// the numbers and the date a fill needs at least one of (agent_for_sale_fill), and an offered row must have to be "already here with its
// details" when typed again (agent_for_sale_request)
const FS_NUMS=['price','listed_on','bedrooms','bathrooms','living_areas','floor_m2','land_m2','cv'];
// an address Tim removed from a panel (agent_for_sale_remove) before ticking it: never his, so never on the list page
const fsRemoved=h=>h.status==='withdrawn'&&((h.field_sources||{}).withdrawn||{}).why==='removed';
// "Type in the addresses" (agent_for_sale_request): the suburb is the part after the last comma, a city, postcode or country after it
// left off; null when the address makes no property key without it
function fsSplitTyped(t){ const segs=t.split(/\s*,\s*/); let n=segs.length;
  while(n>1&&/^((dunedin( city)?|new zealand|nz|otago|aotearoa)\s*)?([0-9]{4})?$/.test(segs[n-1].toLowerCase())) n--;
  if(n<2) return null; const sub=segs[n-1].replace(/\s+[0-9]{4}$/,'').trim(), addr=segs.slice(0,n-1).join(', ');
  const k=slAddrKey(addr,sub); return k&&addr.length>=3?{addr,sub,k}:null; }
function fsRpc(name,a,me){ if(offline()) return netFail(); if(!isAgentMe()) return bad('Agent only');
  try{ const l=JSON.parse(localStorage.getItem('mockFsCalls')||'[]'); l.push({name,a}); localStorage.setItem('mockFsCalls',JSON.stringify(l)); }catch(_){}
  const cmp=(x,y)=>x<y?-1:x>y?1:0, td=fsToday(), av=id=>(DB.appraisal_views||[]).find(v=>v.id===id);
  if(name==='agent_for_sale_list'){ const f=a.p_filter&&typeof a.p_filter==='object'?a.p_filter:{}, st=String(f.status||'').trim().toLowerCase()||'for_sale', q=String(f.q||'').trim().toLowerCase();
    if(!['for_sale','to_check','sold','withdrawn','all'].includes(st)) return bad('Choose For sale, To check, Sold, Withdrawn or All');
    // counts from the rows' own columns; only the page's rows (50 a page, as agent_sales_library) drawn
    const pg=/^[0-9]{1,5}$/.test(String(f.page??''))?+f.page:0, sz=50;
    const ask=h=>{ const since=[h.listed_on,h.checked_on,fsDay(h.created_at)].filter(Boolean).sort().pop(); return h.status==='for_sale'&&slDays(td,since)>=84; };
    const L=FSH().filter(h=>h.status!=='offered'&&!fsRemoved(h)).map(h=>({h,ask:ask(h)})), counts={for_sale:L.filter(x=>x.h.status==='for_sale').length,sold:L.filter(x=>x.h.status==='sold').length,to_check:L.filter(x=>x.ask).length,withdrawn:L.filter(x=>x.h.status==='withdrawn').length};
    const R=L.filter(x=>(st==='all'||(st==='to_check'&&x.ask)||x.h.status===st)&&(!q||apFinds(x.h.address+' '+x.h.suburb,q)))
      .sort((x,y)=>(y.ask-x.ask)||((y.h.status==='for_sale')-(x.h.status==='for_sale'))||(x.h.listed_on==null)-(y.h.listed_on==null)||-cmp(x.h.listed_on||'',y.h.listed_on||'')||cmp(x.h.address,y.h.address)||cmp(x.h.id,y.h.id));
    return ok({status:st,counts,total:R.length,page:pg,size:sz,rows:R.slice(pg*sz,pg*sz+sz).map(x=>fsJson(x.h))}); }
  if(name==='agent_for_sale_near'){ const v=av(a.p_appraisal); if(!v) return bad('Appraisal not found');
    const sub=apOne((v.setup||{}).suburb||window.APPR.addrParts(v.address||'').suburb||''), subs=sub?apJoined(sub):[], low=subs.map(x=>x.toLowerCase());
    const on=new Set((DB.appraisal_comps||[]).filter(c=>c.appraisal_id===v.id&&c.for_sale_id).map(c=>c.for_sale_id));
    const g=h=>h.status==='offered'?0:low.includes(apOne(h.suburb).toLowerCase())?1:2;
    const rows=FSH().filter(h=>(h.status==='for_sale'||(h.status==='offered'&&(h.offered_for===v.id||(h.offered_for_more||[]).includes(v.id))))&&!on.has(h.id)).sort((x,y)=>(g(x)-g(y))||(x.listed_on==null)-(y.listed_on==null)||-cmp(x.listed_on||'',y.listed_on||'')||cmp(x.address,y.address)||cmp(x.id,y.id)).slice(0,80)
      .map(h=>Object.assign(fsJson(h),{near:['here','suburb','other'][g(h)],appraisals:new Set((DB.appraisal_comps||[]).filter(c=>c.for_sale_id===h.id&&c.appraisal_id!==v.id).map(c=>c.appraisal_id)).size}));
    return ok({appraisal_id:v.id,suburb:sub,suburbs:subs,rows}); }
  if(name==='agent_comp_from_for_sale'){ const v=av(a.p_appraisal); if(!v) return bad('Appraisal not found'); if(v.status==='sent') return bad(SENT_MSG);
    const ids=Array.isArray(a.p_ids)?a.p_ids:[]; if(!ids.length) return bad('Tick a home first'); if(ids.length>40) return bad('At most 40 homes at once');
    let pos=Math.max(0,...SLCP().filter(c=>c.appraisal_id===v.id).map(c=>c.position||0)); const comps=[], media=[], skipped=[];
    ids.forEach(i=>{ const h=FSH().find(x=>x.id===i); if(!h){ skipped.push({id:i,why:"That home isn't on the list"}); return; }
      if(!fsOpen(h)){ skipped.push({id:i,address:h.address,why:h.status==='sold'?'It has sold':((h.field_sources||{}).withdrawn||{}).source==='auto'?'It is on your list again under a newer listing':'You marked it withdrawn'}); return; }
      if(SLCP().some(c=>c.appraisal_id===v.id&&c.for_sale_id===h.id)){ skipped.push({id:i,address:h.address,why:'It is already on this appraisal'}); return; }
      if(h.status==='offered'&&h.fill_asked_at){ skipped.push({id:i,address:h.address,why:'Its details are still loading'}); return; }
      pos++; const n=Object.assign(compDefaults(),{id:uid(),appraisal_id:v.id,position:pos,status:'listed',address:h.address,suburb:h.suburb,price:h.price,listed_on:h.listed_on,method:apprWording(h.method||'')?'':(h.method||''),
        bedrooms:h.bedrooms,bathrooms:h.bathrooms,living_areas:h.living_areas,floor_m2:h.floor_m2,land_m2:h.land_m2,cv:h.cv,agency:h.agency||'',ad_text:h.ad_text||'',source:{relab:'relab',reinz:'reinz',tim:'tim'}[h.source]||'other',
        source_url:h.source_url||null,gathered_at:h.gathered_at||null,for_sale_id:h.id,photo_hints:[],created_at:now(),updated_at:now()});
      compCheck(n); slCompHook(n,null); SLCP().push(n);
      if(h.status==='offered') fsWrite(h,{status:'for_sale'});   // ticked: Tim's now, and sold at once when its sale is already filed
      const ph=fsPhotos(h); ph.forEach(p=>media.push({comp:n.id,from:p})); comps.push({id:n.id,for_sale_id:h.id,address:h.address,photos:ph.length}); });
    save(); return ok({appraisal_id:v.id,comps,media,skipped}); }
  if(name==='agent_for_sale_save'){ const h=FSH().find(x=>x.id===a.p_id); if(!h) return bad("That home isn't on the list"); const f=a.p_fields&&typeof a.p_fields==='object'?a.p_fields:{};
    if(Object.keys(f).some(k=>!['address','suburb',...FS_FIGS,'listing_id','source_url','note','answer'].includes(k))) return bad("That can't be changed here");
    const n=Object.assign({},h), fs=Object.assign({},h.field_sources||{}); let moved=false;
    try{ Object.keys(f).filter(k=>k!=='note'&&k!=='answer').forEach(k=>{ const v=f[k];
        n[k]={address:()=>{ const t=String(pkText(v,400)||'').replace(/\s+/g,' ').trim(); if(t.length<3||t.length>300) throw new Error('Type the address (3 to 300 characters)'); moved=true; return t; },
          suburb:()=>{ moved=true; return String(pkText(v,100)||'').replace(/\s+/g,' ').trim(); },
          method:()=>{ const m=pkText(v,100)||''; const w=apprWording(m); if(w) throw new Error(w); return m; },price:()=>pkInt(v,1,999999999,'The price'),listed_on:()=>{ const d=pkDate(v,'The date listed'); if(d&&d>td) throw new Error("The date listed can't be in the future"); return d; },
          bedrooms:()=>pkInt(v,0,50,'Bedrooms'),bathrooms:()=>pkDec(v,0,50,'Bathrooms'),living_areas:()=>pkInt(v,0,9,'Living areas'),floor_m2:()=>pkDec(v,0.1,99999,'The floor area'),land_m2:()=>pkDec(v,0.1,99999999,'The land area'),
          cv:()=>pkInt(v,1,999999999,'The capital value'),agency:()=>pkText(v,150)||'',ad_text:()=>pkText(v,8000)||'',listing_id:()=>{ const l=pkText(v,200); if(l&&FSH().some(x=>x.listing_id===l&&x.id!==h.id)) throw new Error('Another home on the list has that listing number'); return l; },
          source_url:()=>pkUrl(v)}[k]();
        fs[k]={source:'tim',at:now(),corrected:true}; });
      if('note' in f) n.note=(pkText(f.note,4000)||'');
      const ans=String(f.answer||'').toLowerCase();
      if(ans==='still'){ if(h.status!=='for_sale') throw new Error('Only a home for sale can be checked'); n.checked_on=td; }
      else if(ans==='withdrawn'){ if(!fsOpen(h)) throw new Error('Only a home for sale can be marked withdrawn'); n.status='withdrawn'; fs.withdrawn={source:'tim',at:now()}; }
      else if(ans==='back'){ if(h.status!=='withdrawn'&&h.status!=='sold') throw new Error('Only a withdrawn or sold home can come back on the market');
        // from sold: that sale isn't this home's, so it never marks it again (not_sale_ids), and the unmarking is recorded
        if(h.status==='sold'){ n.not_sale_ids=(h.not_sale_ids||[]).concat(h.sale_id&&!(h.not_sale_ids||[]).includes(h.sale_id)?[h.sale_id]:[]); fs.sold={source:'tim',at:now(),unmarked:h.sale_id||null}; n.sale_id=null; n.sold_marked_at=null; }
        n.status='for_sale'; n.checked_on=td; }
      else if(ans) throw new Error('Answer still, withdrawn or back');
      // two homes on the market never share an address
      if(fsOpen(n)&&FSH().some(x=>x.id!==h.id&&fsOpen(x)&&x.addr_key===slAddrKey(n.address,n.suburb))) throw new Error(moved?'Another home on your list has that address':'This home is already on the list again');
      const p={}; ['address','suburb',...FS_FIGS,'listing_id','source_url','note','status','checked_on','sale_id','sold_marked_at','not_sale_ids'].forEach(k=>{ p[k]=n[k]; }); p.field_sources=fs;
      try{ fsWrite(h,p); }catch(e){ if(e.code==='23505') throw new Error(/listing_key/.test(e.message)?'Another home on the list has that listing number':'Another home on your list has that address'); throw e; }
    }catch(e){ return bad(e.message); }
    save(); return ok(fsJson(h)); }
  if(name==='agent_for_sale_offer'){ const v=av(a.p_appraisal); if(!v) return bad('Appraisal not found'); if(v.status==='sent') return bad(SENT_MSG); const P=a.p_pack;
    if(!P||typeof P!=='object'||Array.isArray(P)||P.format!=='mre.comps/1') return bad("That isn't a comparables pack (format mre.comps/1)"); if(!Array.isArray(P.comps)) return bad('The pack has no list of homes'); if(P.comps.length>60) return bad('At most 60 homes in one pack');
    const dSrc=(pkText(P.source,20)||'relab').toLowerCase(); let dAt; try{ dAt=pkTs(P.gathered_at)||now(); }catch(e){ return bad('The date the pack was gathered must be a date and time'); }
    let added=0, notListed=0; const known=[], skipped=[], ids=[];
    P.comps.forEach((c,i0)=>{ const i=i0+1; let addr='';
      try{ if(!c||typeof c!=='object'||Array.isArray(c)) throw new Error("It isn't written as a home"); if((pkText(c.status,20)||'sold').toLowerCase()!=='listed'){ notListed++; return; }
        addr=String(pkText(c.address,400)||'').replace(/\s+/g,' '); if(addr.length<3) throw new Error('It has no address'); if(addr.length>300) throw new Error('Its address is too long');
        let src=(pkText(c.source,20)||dSrc).toLowerCase(); src=['relab','reinz','tim'].includes(src)?src:'report';
        const x={suburb:pkText(c.suburb,100)||'',price:pkInt(c.price,1,999999999,'The price'),listed_on:pkDate(c.listed_on,'The date listed'),method:pkText(c.method,100),bedrooms:pkInt(c.bedrooms,0,50,'Bedrooms'),bathrooms:pkDec(c.bathrooms,0,50,'Bathrooms'),
          living_areas:pkInt(c.living_areas,0,9,'Living areas'),floor_m2:pkDec(c.floor_m2,0.1,99999,'The floor area'),land_m2:pkDec(c.land_m2,0.1,99999999,'The land area'),cv:pkInt(c.cv,1,999999999,'The capital value'),agency:pkText(c.agency,150),ad_text:pkText(c.ad_text,8000),
          url:pkUrl(c.url),ref:pkText(c.ref,200),listing_id:pkText(c.listing_id,200),gathered_at:pkTs(c.gathered_at)||dAt};
        if(x.method&&apprWording(x.method)) x.method=null;
        const inc={}; ['method','price','listed_on','bedrooms','bathrooms','living_areas','floor_m2','land_m2','cv','agency','ad_text'].forEach(k=>{ if(x[k]!=null) inc[k]=x[k]; }); if(x.url) inc.source_url=x.url;
        const k=slAddrKey(addr,x.suburb); let h=x.listing_id?FSH().find(y=>y.listing_id===x.listing_id):null; if(!h&&k) h=FSH().find(y=>fsOpen(y)&&y.addr_key===k)||null;
        if(h&&h.status==='sold') throw new Error('It is on your For-sale list as sold'); if(h&&h.status==='withdrawn') throw new Error('You marked it withdrawn. Put it back on the market from the For-sale list first');
        if(h){ const fs=Object.assign({},h.field_sources||{}), ch=[], p={};
          Object.keys(inc).forEach(f=>{ if((fs[f]||{}).corrected===true) return; if(!same(h[f]??null,inc[f])){ ch.push(f); p[f]=inc[f]; } fs[f]={source:src,at:x.gathered_at}; });
          p.field_sources=fs; if(!h.listing_id&&x.listing_id&&!FSH().some(y=>y.listing_id===x.listing_id)) p.listing_id=x.listing_id; if(!h.gathered_at||x.gathered_at>h.gathered_at) p.gathered_at=x.gathered_at;
          // a home already offered for another appraisal stays offered for it, and is offered for this one too (offered_for_more)
          if(h.status==='offered'){ p.offered_for=h.offered_for||v.id; p.offered_for_more=p.offered_for!==v.id&&!(h.offered_for_more||[]).includes(v.id)?(h.offered_for_more||[]).concat([v.id]):(h.offered_for_more||[]); }
          fsWrite(h,p);   // a home for sale is matched afresh (a new listing number may find its sale), so its status is read back
          known.push({n:i,id:h.id,address:h.address,status:h.status,changed:ch}); ids.push(h.id); }
        else { const fs={}; Object.keys(inc).forEach(f=>{ fs[f]={source:src,at:x.gathered_at}; });
          const n=fsNew({address:addr,suburb:x.suburb,listing_id:x.listing_id,status:'offered',offered_for:v.id,method:x.method||'',price:x.price,listed_on:x.listed_on,bedrooms:x.bedrooms,bathrooms:x.bathrooms,living_areas:x.living_areas,floor_m2:x.floor_m2,land_m2:x.land_m2,cv:x.cv,
            agency:x.agency||'',ad_text:x.ad_text||'',source:src,source_ref:x.ref,source_url:x.url,gathered_at:x.gathered_at,field_sources:fs});
          added++; ids.push(n.id); }
      // each reason in plain words, as the database: a double tap; our own reasons as they are; "gathered_at" in words; anything else plainly
      }catch(e){ const m=e.message||''; skipped.push({n:i,address:addr,why:/duplicate key/.test(m)?'It was being added to your list at the same moment. Bring the pack in again'
        :/^gathered_at /.test(m)?'The date it was gathered must be a date and time':/violates check constraint/.test(m)?'One of its figures is outside what the list can keep':m||"It couldn't be read"}); } });
    save(); return ok({added,known,not_listed:notListed,skipped,ids}); }
  // "Type in the addresses": each filed as offered for the appraisal and waiting for Claude (fill_asked_at); one for sale reported as
  // already on the list (on_this when on this appraisal); one only offered with its figures offered here too and reported as already
  // there (offered: ready to tick), never back to waiting; one only offered and waiting or not found asked again and offered here too;
  // a draft or ready appraisal only; each reason plainly
  if(name==='agent_for_sale_request'){ const v=av(a.p_appraisal); if(!v) return bad('Appraisal not found');
    if(!['draft','ready'].includes(v.status)) return bad("This appraisal isn't being prepared any more. Make an updated version to add homes");
    const L=Array.isArray(a.p_addresses)?a.p_addresses:null, live=(L||[]).filter(x=>String(x??'').trim());
    if(!live.length) return bad('Type at least one address'); if(live.length>20) return bad('At most 20 addresses at once');
    const asked=[], already=[], refused=[], seen=new Set();
    L.forEach(t0=>{ const typed=String(t0??'').replace(/\s+/g,' ').trim(); if(!typed) return;
      try{ if(typed.length<3||typed.length>300) throw new Error('Type the address (3 to 300 characters)');
        const sp=fsSplitTyped(typed); if(!sp) throw new Error('Add the suburb, e.g. 14 Sample Street, Saint Clair'); if(sp.sub.length>100) throw new Error('The suburb is too long');
        if(seen.has(sp.k)) return; seen.add(sp.k);
        const h=FSH().find(x=>fsOpen(x)&&x.addr_key===sp.k);
        if(h&&h.status==='for_sale') already.push({typed,id:h.id,address:h.address,suburb:h.suburb,on_this:SLCP().some(c=>c.appraisal_id===v.id&&c.for_sale_id===h.id)});
        // "already here with its details" only with at least one number or date (as a fill needs); words alone: asked again
        else if(h&&!h.fill_asked_at&&((h.field_sources||{}).fill||{}).not_found!==true&&FS_NUMS.some(k=>h[k]!=null)){ const of=h.offered_for||v.id;
          fsWrite(h,{offered_for:of,offered_for_more:of!==v.id&&!(h.offered_for_more||[]).includes(v.id)?(h.offered_for_more||[]).concat([v.id]):(h.offered_for_more||[])});
          already.push({typed,id:h.id,address:h.address,suburb:h.suburb,on_this:false,offered:true}); }
        else if(h){ const fs=Object.assign({},h.field_sources||{}); delete fs.fill; const of=h.offered_for||v.id;
          fsWrite(h,{fill_asked_at:now(),field_sources:fs,offered_for:of,offered_for_more:of!==v.id&&!(h.offered_for_more||[]).includes(v.id)?(h.offered_for_more||[]).concat([v.id]):(h.offered_for_more||[])});
          asked.push({typed,id:h.id,address:h.address,suburb:h.suburb,known:true}); }
        else { const n=fsNew({address:sp.addr,suburb:sp.sub,status:'offered',offered_for:v.id,source:'tim',fill_asked_at:now()}); asked.push({typed,id:n.id,address:n.address,suburb:n.suburb,known:false}); }
      }catch(e){ const m=e.message||''; refused.push({typed,why:/duplicate key/.test(m)?'It was being added to your list at the same moment. Load their details again':m||"It couldn't be read"}); } });
    save(); return ok({appraisal_id:v.id,asked,already,refused}); }
  // for Claude's run: every typed address still waiting, on an appraisal still being prepared (offered_for, else the first of
  // offered_for_more that is), oldest first
  if(name==='agent_for_sale_waiting'){ const ap=h=>[h.offered_for].concat(h.offered_for_more||[]).find(x=>x&&['draft','ready'].includes((av(x)||{}).status))||null;
    return ok(FSH().filter(h=>h.status==='offered'&&h.fill_asked_at&&ap(h)).sort((x,y)=>cmp(x.fill_asked_at,y.fill_asked_at)||cmp(x.id,y.id)).map(h=>({id:h.id,address:h.address,suburb:h.suburb,appraisal_id:ap(h)}))); }
  // Claude's run fills one waiting address from reinz or relab (never a field Tim corrected; a listing number another row has left
  // off), or marks it not found; it stays offered until Tim ticks it
  if(name==='agent_for_sale_fill'){ const src=String(a.p_source??'').trim().toLowerCase(); if(!['reinz','relab'].includes(src)) return bad('Say where the details came from: reinz or relab');
    const f=a.p_fields&&typeof a.p_fields==='object'&&!Array.isArray(a.p_fields)?a.p_fields:null; if(!f) return bad('The details must be written as fields');
    const h=FSH().find(x=>x.id===a.p_id); if(!h) return bad("That home isn't on the list"); if(h.status!=='offered'||!h.fill_asked_at) return bad("That home isn't waiting for its details");
    if(![h.offered_for].concat(h.offered_for_more||[]).some(x=>x&&['draft','ready'].includes((av(x)||{}).status))) return bad("Its appraisal isn't being prepared any more, so its details aren't needed");
    if(Object.keys(f).some(k=>![...FS_FIGS,'listing_id','source_url','not_found','why'].includes(k))) return bad("That can't be filled here");
    const at_=now();
    if(f.not_found===true){ const why=pkText(f.why,300)||('Not found on '+(src==='reinz'?'REINZ':'Relab')); fsWrite(h,{fill_asked_at:null,field_sources:Object.assign({},h.field_sources||{},{fill:{source:src,at:at_,not_found:true,why}})}); save(); return ok({id:h.id,not_found:true,why}); }
    let x; try{ x={price:pkInt(f.price,1,999999999,'The price'),listed_on:pkDate(f.listed_on,'The date listed'),method:pkText(f.method,100),bedrooms:pkInt(f.bedrooms,0,50,'Bedrooms'),bathrooms:pkDec(f.bathrooms,0,50,'Bathrooms'),
      living_areas:pkInt(f.living_areas,0,9,'Living areas'),floor_m2:pkDec(f.floor_m2,0.1,99999,'The floor area'),land_m2:pkDec(f.land_m2,0.1,99999999,'The land area'),cv:pkInt(f.cv,1,999999999,'The capital value'),
      agency:pkText(f.agency,150),ad_text:pkText(f.ad_text,8000),source_url:pkUrl(f.source_url),listing_id:pkText(f.listing_id,200)}; }catch(e){ return bad(e.message); }
    // as Tim's own save: a listing date is today or earlier
    if(x.listed_on&&x.listed_on>td) return bad("The date listed can't be in the future");
    // an old listing is never filed as current: listed more than 12 months ago
    if(x.listed_on){ const [y,m,dd]=td.split('-').map(Number), yr=`${y-1}-${String(m).padStart(2,'0')}-${String(Math.min(dd,new Date(Date.UTC(y-1,m,0)).getUTCDate())).padStart(2,'0')}`;   // as td - interval '12 months'
      if(x.listed_on<yr) return bad("The date listed is over 12 months ago, so it isn't a current listing: mark it not found instead"); }
    if(x.method&&apprWording(x.method)) x.method=null;
    // nothing read: at least one number or date; words (method, agency, ad text), a link or a listing number alone are not a reading
    if(!FS_NUMS.some(k=>x[k]!=null)) return bad('Nothing was read for it: mark it not found instead');
    // where it was loaded from (the panel says "Loaded from Relab")
    const fs=Object.assign({},h.field_sources||{},{fill:{source:src,at:at_,not_found:false}}); const p={}, filled=[], kept=[]; let lidOff=false;
    [...FS_FIGS,'source_url'].filter(k=>x[k]!=null).sort().forEach(k=>{ if((fs[k]||{}).corrected===true){ kept.push(k); return; } filled.push(k); p[k]=x[k]; fs[k]={source:src,at:at_}; });
    if(x.listing_id!=null){ if((fs.listing_id||{}).corrected===true) kept.push('listing_id'); else if(FSH().some(y=>y.listing_id===x.listing_id&&y.id!==h.id)) lidOff=true; else { filled.push('listing_id'); p.listing_id=x.listing_id; fs.listing_id={source:src,at:at_}; } }
    Object.assign(p,{source:src,gathered_at:at_,field_sources:fs,fill_asked_at:null});
    try{ fsWrite(h,p); }catch(e){ return bad(/listing_key/.test(e.message||'')?'Another home on the list has that listing number':'One of its figures is outside what the list can keep'); }
    save(); return ok({id:h.id,not_found:false,filled,kept,listing_id_left_off:lidOff}); }
  // "Remove" on a typed address still waiting or not found: offered for another appraisal too, it only leaves this panel; else
  // withdrawn as Tim's removal (field_sources.withdrawn {source tim, why removed}), its listing number let go, never on the list page
  if(name==='agent_for_sale_remove'){ const v=av(a.p_appraisal); if(!v) return bad('Appraisal not found');
    // only while the appraisal is being prepared (draft or ready), as typing an address, in words for removing (as 067)
    if(!['draft','ready'].includes(v.status)) return bad("This appraisal isn't being prepared any more. Make an updated version to change its homes");
    const h=FSH().find(x=>x.id===a.p_id); if(!h) return bad("That home isn't on the list");
    if(fsRemoved(h)) return bad('That address has been removed already');
    if(h.status!=='offered') return bad('It is on your For-sale list now. Mark it withdrawn there instead');
    if(h.offered_for!==v.id&&!(h.offered_for_more||[]).includes(v.id)) return bad("That home isn't offered for this appraisal");
    if(!h.fill_asked_at&&((h.field_sources||{}).fill||{}).not_found!==true) return bad('Only an address still loading, or not found, can be removed here');
    const rest=[h.offered_for].concat(h.offered_for_more||[]).filter(x=>x&&x!==v.id);
    if(rest.length){ fsWrite(h,{offered_for:rest[0],offered_for_more:rest.slice(1)}); save(); return ok({id:h.id,removed:'here'}); }
    fsWrite(h,{status:'withdrawn',listing_id:null,field_sources:Object.assign({},h.field_sources||{},{withdrawn:{source:'tim',at:now(),why:'removed'}})});
    save(); return ok({id:h.id,removed:'list'}); }
  if(name==='agent_for_sale_needs'){ const out=[];
    // an appraisal still being prepared only (draft or ready): never one presented, archived or sent
    (DB.appraisal_comps||[]).forEach(c=>{ const v=av(c.appraisal_id); if(!v||!['draft','ready'].includes(v.status)||c.status!=='listed'||c.sold_seen_at||!c.for_sale_id) return; const h=FSH().find(x=>x.id===c.for_sale_id); if(!h||h.status!=='sold'||!h.sale_id) return;
      const s=slRead('tim',[h.sale_id])[0]; if(!s) return;
      out.push({comp_id:c.id,appraisal_id:v.id,home:v.address,address:c.address,for_sale_id:h.id,sale_id:s.id,sold_on:s.sold_on,price:s.price,source:s.source,from_comps:s.from_comps,marked_at:h.sold_marked_at,_pos:c.position||0}); });
    return ok(out.sort((x,y)=>-cmp(x.marked_at||'',y.marked_at||'')||cmp(x.home,y.home)||(x._pos-y._pos)||cmp(x.comp_id,y.comp_id)).map(x=>{ delete x._pos; return x; })); }
  if(name==='agent_comp_for_sale_swap'||name==='agent_comp_sold_seen'){ const c=SLCP().find(x=>x.id===a.p_comp); if(!c) return bad("That comparable isn't there any more"); if(avSent(c.appraisal_id)) return bad(SENT_MSG);
    if(!['draft','ready'].includes((av(c.appraisal_id)||{}).status)) return bad("This appraisal isn't a draft any more, so its comparables are left as they are");
    if(name==='agent_comp_sold_seen'){ c.sold_seen_at=now(); c.updated_at=now(); save(); return ok({id:c.id,sold_seen_at:c.sold_seen_at}); }
    if(c.status!=='listed') return bad('It is already shown as a sale'); const h=FSH().find(x=>x.id===c.for_sale_id); if(!h||h.status!=='sold'||!h.sale_id) return bad("That home hasn't been marked sold");
    if(SLCP().some(x=>x.appraisal_id===c.appraisal_id&&x.sale_id===h.sale_id)) return bad('That sale is already a comparable on this appraisal');
    const old=JSON.parse(JSON.stringify(c)); Object.assign(c,{status:'sold',sale_id:h.sale_id,days_on_market:null,sold_seen_at:null,updated_at:now()}); slCompHook(c,old); save();
    return ok({id:c.id,status:c.status,sale_id:c.sale_id,price:c.price,sold_on:c.sold_on,position:c.position}); }
  return bad('Unknown function'); }
// the storage watch: Supabase Pro's included limits by default, an alert at 80%, one open per kind
const SWS=()=>{ const L=(DB.storage_watch_settings||=[]); if(!L.length) L.push({id:true,plan:'Supabase Pro',db_limit_bytes:8589934592,storage_limit_bytes:107374182400,alert_pct:80,note:"Assumed: the Supabase Pro plan's included 8 GB database disk and 100 GB file storage (read 2 December 2026). Change them if the plan changes.",updated_at:now(),updated_by:null}); return L[0]; };
function slUsage(){ const st=SWS(), u=JSON.parse(localStorage.getItem('mockStorageUse')||'null')||{db:52428800,files:Object.values(SO()).reduce((t,o)=>t+(+o.size||0),0)}, pc=(a,b)=>Math.round(1000*a/b)/10;
  const bk={}; Object.values(SO()).forEach(o=>{ const b=o.bucket||'property-files'; (bk[b]||={bucket:b,bytes:0,files:0}); bk[b].bytes+=+o.size||0; bk[b].files++; });
  return {plan:st.plan,alert_pct:st.alert_pct,note:st.note,database:{used:u.db,limit:st.db_limit_bytes,pct:pc(u.db,st.db_limit_bytes)},storage:{used:u.files,limit:st.storage_limit_bytes,pct:pc(u.files,st.storage_limit_bytes),buckets:Object.values(bk).sort((a,b)=>b.bytes-a.bytes)}}; }
function slWatchCheck(){ const u=slUsage(), A=(DB.storage_alerts||=[]), raised=[]; ['database','storage'].forEach(k=>{ if(u[k].pct>=u.alert_pct&&!A.some(a=>a.kind===k&&(!a.seen_at||a.raised_at>new Date(Date.now()-7*864e5).toISOString()))){ A.push({id:uid(),kind:k,used_bytes:u[k].used,limit_bytes:u[k].limit,pct:u[k].pct,raised_at:now(),seen_at:null,seen_by:null}); raised.push(k); } }); if(raised.length) save(); return Object.assign(u,{raised}); }
// 056: the DwellHub connection. DB.dwellhub stands in for dwellhub_link, dwellhub_sent and dwellhub_sends; dhInvoke stands in for the
// dwellhub edge function with DwellHub behind it (no network). localStorage dhMode: 'notListed' (the return address isn't on DwellHub's
// list), 'waiting' (the undertaking has changed), 'reject1' (DwellHub refuses the first new sale), 'lost' (the connection needs
// reconnecting). What "DwellHub holds" is DB.dwellhub.sent; every call is kept in DB.dwellhub.calls for the tests to read.
const DHUB=()=>(DB.dwellhub||={status:'none',note:'',connected_at:null,connected_by:null,full_sent_at:null,sent:{},sends:[],calls:[],pending:null});
function dhCurrent(){ const o={}, adsOn=!!DHUB().send_adverts;slRead('export').filter(r=>r.counts&&!r.left_out&&+r.price>=1000&&r.sold_on&&String(r.suburb||'').trim()&&String(r.address||'').trim()).forEach(r=>{
  const rec={id:String(r.id),street:String(r.address).split(',')[0].trim(),suburb:r.suburb,sale_price:+r.price,sale_date:r.sold_on,days_to_sell:r.days_to_sell,category:r.property_type||null,method:r.method||null,bedrooms:r.bedrooms,floor_area:r.floor_m2,land_area_m2:r.land_m2}; if(adsOn&&slAdvert(r.id).trim()) rec.advert=slAdvert(r.id).trim();   // 091: only while his setting is on
  o[r.id]={rec,hash:JSON.stringify(rec)}; }); return o; }
function dhOutbox(scope){ const H=DHUB(), cur=dhCurrent(), del=Object.keys(H.sent).filter(id=>H.sent[id].status!=='rejected'&&!cur[id]).map(id=>({id,hash:null,rec:{id,deleted:true}}));
  const up=Object.keys(cur).filter(id=>H.sent[id]?H.sent[id].hash!==cur[id].hash:scope!=='known').sort((a,b)=>(!H.sent[a])-(!H.sent[b])||(cur[a].rec.sale_date<cur[b].rec.sale_date?1:-1)).map(id=>({id,hash:cur[id].hash,rec:cur[id].rec}));
  return del.concat(up); }
function dhStatusRpc(){ if(offline()) return netFail(); if(!isAgentMe()) return bad('Agent only'); const H=DHUB();
  return ok({status:H.status,note:H.note,connected_at:H.connected_at,connected_by:H.connected_by,full_sent_at:H.full_sent_at,refresh_expires_at:null,send_adverts:!!H.send_adverts,
    held:Object.values(H.sent).filter(x=>x.status!=='rejected').length,waiting:dhOutbox('all').length,waiting_known:dhOutbox('known').length,library:Object.keys(dhCurrent()).length,
    rejected:Object.keys(H.sent).filter(id=>H.sent[id].status==='rejected').map(id=>{ const s=MSL().find(x=>x.id===id); return {id,address:s?s.address:null,suburb:s?s.suburb:null,reason:H.sent[id].reason}; }),
    sends:H.sends.slice().reverse().slice(0,5)}); }
function dhInvoke(o){ if(offline()) return netFail(); const b=(o&&o.body)||{}, H=DHUB(), mode=localStorage.getItem('dhMode')||''; if(!isAgentMe()) return fnErr(403,{error:'Not allowed'});
  H.calls.push(b.action+(b.scope?':'+b.scope:''));
  if(b.action==='start'){ if(mode==='notListed'){ save(); return ok({ok:false,state:'not_listed',message:"DwellHub doesn't have the portal's return address yet. On DwellHub's Platform page, add this address exactly, then tap Connect DwellHub again: https://portal.dunnerstunner.co.nz/dwellhub/callback"}); }
    H.pending='RBSTATE'+'x'.repeat(40); save(); return ok({ok:true,url:'https://www.dwellhub.nz/agent/connect/dhq_rbtest'}); }
  if(b.action==='finish'){ const good=H.pending&&b.state===H.pending; H.pending=null;
    if(b.denied){ save(); return ok({ok:false,state:'declined',message:'You chose not to connect, so nothing has changed.'}); }
    if(!good||!b.code){ save(); return ok({ok:false,state:'expired',message:'That approval has run out or was already used. Tap Connect DwellHub again.'}); }
    H.status='connected'; H.note=''; H.connected_at=now(); H.connected_by=S.user.email; save(); return ok({ok:true,state:'connected'}); }
  if(b.action==='send'){ if(mode==='lost'&&H.status!=='none'){ H.status='reconnect'; H.note='DwellHub needs connecting again. Tap Reconnect DwellHub.'; }
    if(H.status!=='connected'&&H.status!=='waiting'){ save(); return ok({ok:false,state:'reconnect',message:'DwellHub needs connecting again. Tap Reconnect DwellHub.'}); }
    const scope=b.scope==='trial'?'trial':b.scope==='all'?'all':(H.full_sent_at?'all':'known'); let items=dhOutbox(scope); if(b.scope==='trial') items=items.slice(0,5);
    if(!items.length){ save(); return ok({ok:true,state:'nothing',sent:0,waiting:0}); }
    const log={send_id:'portal-rb-'+(H.sends.length+1),trigger:b.scope,started_at:now(),finished_at:now(),added:0,changed:0,unchanged:0,removed:0,not_found:0,rejected:0,error:''}; H.sends.push(log);
    if(mode==='waiting'){ H.status='waiting'; H.note='DwellHub has updated its undertaking. Open DwellHub, Sales data, and accept the updated undertaking. Nothing is lost: what is waiting goes as soon as you have.'; log.error=H.note; save(); return ok({ok:false,state:'waiting',message:H.note,send_id:log.send_id,sent:0,waiting:items.length}); }
    let rej=mode==='reject1';
    items.forEach(i=>{ if(i.rec.deleted){ delete H.sent[i.id]; log.removed++; } else if(rej&&!H.sent[i.id]){ rej=false; H.sent[i.id]={hash:i.hash,status:'rejected',reason:'A sale needs a suburb.'}; log.rejected++; } else { const was=H.sent[i.id]; H.sent[i.id]={hash:i.hash,status:was&&was.status!=='rejected'?'changed':'added',reason:''}; log[was&&was.status!=='rejected'?'changed':'added']++; } });
    H.status='connected'; H.note=''; if(b.scope==='all'&&!dhOutbox('all').length) H.full_sent_at=H.full_sent_at||now(); save();
    return ok({ok:true,state:'ok',message:'',send_id:log.send_id,sent:items.length,waiting:b.scope==='trial'?Math.max(0,dhOutbox('all').length):0}); }
  if(b.action==='stop'){ H.status='stopped'; H.note='You stopped the connection.'; save(); return ok({ok:true,state:'stopped',told:true}); }
  return fnErr(400,{error:'Bad request'}); }
// The directory (lawyers and agents): mirrors agent_directory, _refresh, _correct and _uncorrect in migrations/*_directory.sql, with the same
// matching, refusals and words. A refused call changes nothing (the whole of the directory is put back, as the database's rollback does).
const DIR_RPCS=['agent_directory','agent_directory_refresh','agent_directory_correct','agent_directory_uncorrect'];
const DIR_T=['law_firms','lawyers','agencies','licensees','directory_corrections','directory_runs'], DIR_KIND={firm:'law_firms',lawyer:'lawyers',agency:'agencies',licensee:'licensees'};
const DIR_RAW={firm:['name','phone','address','postal_address'],lawyer:['name','areas','property_section','accredited','phone','email','address','postal_address'],agency:['agency','office','company'],licensee:['name','licence_number']};
const dT=t=>(DB[t]||=[]), dWs=t=>String(t==null?'':t).replace(/\s+/g,' ').trim(), dEq=(x,y)=>JSON.stringify(x)===JSON.stringify(y), dCmp=(x,y)=>x<y?-1:x>y?1:0;
const dFold=t=>String(t||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().replace(/&/g,' and ').replace(/['`\u00b4\u2018\u2019\u02bb\u02bc]/g,'').replace(/[^a-z0-9]+/g,' ').trim()||String(t||'').trim().toLowerCase();
const dLic=t=>dFold(t).replace(/ /g,''), dCo=c=>dFold(c).replace(/\bltd$/,'limited'), dOwn=c=>dCo(c)==='mcguire real estate limited';
const dFits=(x,y)=>{ if(x==null||y==null) return false; if(x===y) return true; const p=x.split(' '), q=y.split(' '); return Math.min(p.length,q.length)>=2&&(p.every(w=>q.includes(w))||q.every(w=>p.includes(w))); };
const dProp=(ar,s,c)=>!!s||!!c||(ar||[]).some(t=>/\bproperty\b/.test(dFold(t))&&!/\b(relationships?|matrimonial|intellectual)\b/.test(dFold(t)));
const dAreas=p=>{ const m=new Map(); (Array.isArray(p)?p:[]).filter(x=>typeof x==='string').map(dWs).filter(Boolean).forEach(t=>{ if(!m.has(dFold(t))) m.set(dFold(t),t); }); return [...m].sort((x,y)=>dCmp(x[0],y[0])).map(x=>x[1]); };
const dMail=t=>/^[^\s@<>,;]+@[^\s@<>,;.]+(\.[^\s@<>,;.]+)+$/.test(t);
const dSame=(f,x,y)=>f==='phone'?String(x||'').replace(/[^0-9+]/g,'')===String(y||'').replace(/[^0-9+]/g,''):f==='email'?String(x||'').toLowerCase()===String(y||'').toLowerCase():f==='areas'?x.every(t=>y.includes(t))&&y.every(t=>x.includes(t)):dEq(x,y);
const dOpen=(k,id,f)=>dT('directory_corrections').find(c=>c.kind===k&&c.record_id===id&&c.field===f&&!c.cleared_at);
const dRaw=(k,r)=>Object.fromEntries(DIR_RAW[k].map(f=>[f,r[f]]));
const dShown=(k,r)=>{ const raw=dRaw(k,r), v={...raw}, c={}; dT('directory_corrections').filter(x=>x.kind===k&&x.record_id===r.id&&!x.cleared_at).forEach(x=>{ v[x.field]=x.value; c[x.field]={value:x.value,register:raw[x.field],differs:!dSame(x.field,raw[x.field],x.value),by:x.set_by,at:x.set_at}; }); return {v,c}; };
const dRead=(list,gone)=>{ const law=list==='lawyers', pk=law?'firm':'agency', by=new Map(dT(DIR_KIND[pk]).map(p=>[p.id,Object.assign({r:p},dShown(pk,p))]));
  return dT(list==='lawyers'?'lawyers':'licensees').filter(r=>gone||!r.gone_at).map(r=>{ const s=dShown(law?'lawyer':'licensee',r), p=by.get(r[pk+'_id']), P=p?p.v:{}, base={id:r.id,source:r.source,first_seen:r.first_seen,last_seen:r.last_seen,gone_at:r.gone_at,corrected:s.c,[pk+'_id']:r[pk+'_id'],[pk+'_corrected']:p?p.c:{}};
    return Object.assign(base,s.v,law?{firm:P.name||'',firm_phone:P.phone||'',firm_address:P.address||'',firm_postal_address:P.postal_address||'',property:dProp(s.v.areas,s.v.property_section,s.v.accredited)}:{agency:P.agency||'',office:P.office||'',company:P.company||'',own:!!p&&(dOwn(p.r.company)||dOwn(P.company))}); }); };
function dRow(list,e){ if(!e||typeof e!=='object'||Array.isArray(e)) return {why:'not a row'}; const law=list==='lawyers', v={}, notes=[]; let clr=[];
  const words=law?['name','firm','phone','email','address','postal_address','firm_phone','firm_address','firm_postal_address']:['name','agency','office','company','licence_number'], flags=law?['property_section','accredited']:[];
  for(const [k,x] of Object.entries(e)){
    if(k==='clear'){ if(!Array.isArray(x)){ notes.push('clear must be a list, so nothing was cleared'); continue; } x.forEach(t=>{ if([...words,...flags,...(law?['areas']:[])].includes(t)&&!['name','agency'].includes(t)) clr.push(t); else notes.push("can't clear "+String(t).slice(0,40)); }); }
    else if(words.includes(k)){ if(x===null) continue; if(typeof x!=='string'&&!(k==='licence_number'&&typeof x==='number')){ notes.push(k+" wasn't words, so it was left as it was"); continue; } const t=dWs(x); if(!t) continue;
      const hi=/phone$/.test(k)?60:k==='email'?254:/address$/.test(k)?300:k==='licence_number'?40:200; if(t.length>hi){ if(k==='name') return {why:'the name is too long'}; notes.push(k+' was too long, so it was left as it was'); continue; }
      if(k==='email'&&!dMail(t)){ notes.push("the email didn't look like one, so it was left as it was"); continue; } v[k]=t; }
    else if(flags.includes(k)){ if(typeof x==='boolean') v[k]=x; else if(x!==null) notes.push(k+' must be true or false, so it was left as it was'); }
    else if(k==='areas'&&law){ if(x===null) continue; if(!Array.isArray(x)){ notes.push('areas must be a list, so they were left as they were'); continue; } const ar=dAreas(x); if(!ar.length) continue; if(ar.length>60||ar.some(t=>t.length>100)){ notes.push('areas were too long, so they were left as they were'); continue; } v.areas=ar; }
    else notes.push('nothing reads "'+k.slice(0,40)+'"'); }
  if(!v.name) return {why:'no name'};
  if(!law&&!v.agency&&v.company) v.agency=v.company;
  if(!law&&!v.agency&&v.office){ delete v.office; notes.push('an office with no agency, so it was left as it was'); }
  clr=[...new Set(clr)].filter(t=>!(t in v)); return {v,clear:clr,notes}; }
// the matching, the 80 per cent check, then the writing: one function for both lists, as the two in the database do it
function dRefresh(list,R,on,src,full,fewer,ids){
  const law=list==='lawyers', PT_=dT(law?'law_firms':'agencies'), QT=dT(law?'lawyers':'licensees'), pk=law?'firm':'agency', fkey=pk+'_id', kind=law?'lawyer':'licensee', n=R.length;
  const cnt=()=>({added:0,changed:0,same:0,back:0,gone:0}), C=cnt(), P=cnt(), rid=Array(n).fill(null).map((_,i)=>ids&&ids[i]&&QT.find(x=>x.id===ids[i])||null), again=rid.map(x=>!!x), out=Array(n).fill(null), note=Array(n).fill(null), nk=R.map(r=>r.v?dFold(r.v.name):null), lk=R.map(r=>r.v?dLic(r.v.licence_number):'');
  const key=(ag,of)=>JSON.stringify([dFold(ag),dFold(of)]), pkey=R.map(r=>!r.v?null:law?(r.v.firm?dFold(r.v.firm):null):(r.v.agency?key(r.v.agency,r.v.office):null)), rawKey=p=>law?dFold(p.name):key(p.agency,p.office), corKey=p=>{ const s=dShown(pk,p); return law?(s.c.name?dFold(s.v.name):null):(s.c.agency||s.c.office?key(s.v.agency,s.v.office):null); };
  // an agent's row with an agency and no office names no office: it is put somewhere once the people are matched
  const loose=R.map(r=>!law&&!!r.v.agency&&!r.v.office&&!r.clear.includes('office')); loose.forEach((l,i)=>{ if(l) pkey[i]=null; });
  const order=(x,y)=>(x.gone_at?1:0)-(y.gone_at?1:0), at=new Map(), shownAs=(k,taken)=>PT_.slice().sort(order).find(q=>corKey(q)===k&&!taken.includes(q))||null; [...new Set(pkey.filter(k=>k!=null))].forEach(k=>at.set(k,PT_.find(p=>rawKey(p)===k)||null));
  at.forEach((p,k)=>{ if(!p) at.set(k,shownAs(k,[...at.values()])); });
  const ofAgency=(p,ag)=>{ if(!p) return false; const d=dOpen('agency',p.id,'agency'); return dFold(p.agency)===dFold(ag)||(!!d&&dFold(d.value)===dFold(ag)); }, office=x=>PT_.find(q=>q.id===x.agency_id);   // by the register's name, or the one Tim corrected it to
  const place=i=>pkey[i]==null?null:at.get(pkey[i]), free=x=>!rid.includes(x), named=(k,cor)=>QT.filter(x=>{ const c=dOpen(kind,x.id,'name'); return free(x)&&(cor?!!c&&dFold(c.value)===k:dFold(x.name)===k); }), here=i=>{ const p=place(i); return x=>x[fkey]===(p?p.id:null); }, each=f=>{ for(let i=0;i<n;i++) if(nk[i]!=null&&!rid[i]) f(i); };
  // in each pass, first the record that already says what the row says, fullest rows first, so the same batch again finds the same people
  const size=i=>R[i].v?Object.keys(R[i].v).length+R[i].clear.length:0, full1=R.map((_,i)=>i).sort((x,y)=>size(y)-size(x)||x-y), says=(i,x)=>{ const v=R[i].v, c=R[i].clear, p=place(i); if(x.gone_at||!DIR_RAW[kind].every(f=>f in v?JSON.stringify(x[f])===JSON.stringify(v[f]):!c.includes(f)||x[f]===''||x[f]===false||(Array.isArray(x[f])&&!x[f].length))) return false;
    return law||!v.agency||!!(p&&x.agency_id===p.id)||(loose[i]&&ofAgency(office(x),v.agency)); };
  const passes=f=>[1,2,3,4].forEach(ps=>{ full1.forEach(i=>{ if(nk[i]!=null&&!rid[i]) f(i,ps,x=>says(i,x)); }); each(i=>f(i,ps,Object.assign(()=>true,{any:true}))); });
  // the row's email isn't this record's (nor Tim's for it): never handed over when the record is off the register, or someone else of that name is about
  const low=t=>String(t||'').toLowerCase(), corName=x=>{ const d=dOpen(kind,x.id,'name'); return d?dFold(d.value):null; }, clash=(x,i)=>{ const e=low(R[i].v.email), d=law&&dOpen(kind,x.id,'email'), M=[low(x.email),low(d&&d.value)].filter(Boolean); if(!law||!e||M.includes(e)) return false; if(x.gone_at) return M.length>0; if(!x.email) return false;
    const K=[nk[i],dFold(x.name),corName(x)].filter(k=>k!=null); return nk.filter(k=>k!=null&&K.includes(k)).length>1||QT.some(b=>b!==x&&(K.includes(dFold(b.name))||K.includes(corName(b)))); };
  // off the register, and at another firm now: only the email says it is them
  const theirs=(x,i)=>{ const e=low(R[i].v.email), d=dOpen('lawyer',x.id,'email'); return !!e&&[low(x.email),low(d&&d.value)].includes(e); };
  // first of all the same email with a name that fits, at any firm, when one record and one row have it (a shared one: the very same name)
  if(law){ const rw=R.map((r,i)=>({i,e:r.v?low(r.v.email):''})).filter(x=>x.e), rc=QT.flatMap(x=>{ const d=dOpen(kind,x.id,'email'); return [...new Set([low(x.email),d?low(d.value):''])].filter(Boolean).map(e=>({x,e,k:dFold(x.name),ck:corName(x)})); });
    const by=new Map(); rc.forEach(c=>by.set(c.e,(by.get(c.e)||[]).concat(c))); const pr=rw.flatMap(w=>(by.get(w.e)||[]).filter(c=>dFits(c.k,nk[w.i])||dFits(c.ck,nk[w.i])).map(c=>({i:w.i,e:w.e,x:c.x,same:c.k===nk[w.i]||c.ck===nk[w.i]}))), tally=f=>{ const m=new Map(); pr.forEach(p=>m.set(f(p),(m.get(f(p))||0)+1)); return p=>m.get(f(p)); }, ri=tally(p=>p.i), rx=tally(p=>p.x);
    pr.forEach(p=>{ if(!rid[p.i]&&free(p.x)&&ri(p)===1&&rx(p)===1&&(p.same||(rw.filter(w=>w.e===p.e).length===1&&by.get(p.e).length===1))) rid[p.i]=p.x; }); }
  if(law) passes((i,ps,fit)=>{ const v=R[i].v; if(v.firm&&!place(i)) return; if((ps===1&&!v.email)||(ps===2&&!v.phone)) return; rid[i]=named(nk[i],ps===4).filter(here(i)).filter(fit).filter(x=>!clash(x,i)).filter(x=>ps===1?dSame('email',x.email,v.email):ps===2?dSame('phone',x.phone,v.phone):true).sort(order)[0]||null; });
  else passes((i,ps,fit)=>{ const v=R[i].v; let L;
    if(ps<=2){ if(!lk[i]) return; L=QT.filter(x=>{ const c=dOpen(kind,x.id,'licence_number'), d=dOpen(kind,x.id,'name'); return free(x)&&(dLic(x.licence_number)===lk[i]||(c&&dLic(c.value)===lk[i]))&&(dFold(x.name)===nk[i]||(ps===2&&(dFits(dFold(x.name),nk[i])||(d&&dFits(dFold(d.value),nk[i]))))); }).sort((x,y)=>(dFold(y.name)===nk[i])-(dFold(x.name)===nk[i])||order(x,y)); }
    else { const clash=x=>lk[i]&&dLic(x.licence_number)&&dLic(x.licence_number)!==lk[i]?1:0, p=place(i); L=named(nk[i],ps===4).filter(x=>{ if(!v.agency) return !x.agency_id; return v.office?!!p&&x.agency_id===p.id:ofAgency(office(x),v.agency); }).sort((x,y)=>clash(x)-clash(y)||order(x,y)); }
    const co=x=>{ const s=PT_.find(q=>q.id===x.agency_id); return !fit.any&&s&&v.company&&s.company===v.company?0:1; }; rid[i]=L.filter(fit).sort((x,y)=>co(x)-co(y))[0]||null; });
  [false,true].forEach(cor=>each(i=>{ let L=named(nk[i],cor).sort(order); if(!law) L=L.filter(x=>!x.gone_at); if(!L.length) return; const cur=L.filter(x=>!x.gone_at).length, rows=nk.filter((k,j)=>k===nk[i]&&!rid[j]).length;
    if(rows===1&&(cur===1||(cur===0&&L.length===1))){ if(!law&&lk[i]&&dLic(L[0].licence_number)&&dLic(L[0].licence_number)!==lk[i]) note[i]='the same name is here with another agency and another licence number, so it was taken as someone else: added'; else if(clash(L[0],i)||(law&&L[0].gone_at&&R[i].v.firm&&!theirs(L[0],i))) note[i]=L[0].gone_at?"someone with this name was here before at another firm or with another email and is off the register, so it couldn't tell if it is them: added":"more than one with this name, and this email is new here, so it couldn't tell which: added"; else { rid[i]=L[0]; note[i]=null; } }
    else note[i]="more than one with this name and not at the same "+pk+", so it couldn't tell which: added"; }));
  if(!law) each(i=>{ if(note[i]) return; if(lk[i]&&QT.some(x=>dLic(x.licence_number)===lk[i])) note[i]='that licence number is here under another name: added'; else if(QT.some(x=>dFold(x.name)===nk[i]&&x.gone_at&&free(x))) note[i]="someone with this name was here before at another agency and is off the register, so it couldn't tell if it is them: added"; });
  if(!law) rid.forEach((x,i)=>{ if(!x||!lk[i]) return; const k=dLic(x.licence_number), d=dOpen(kind,x.id,'licence_number'); if(k&&k!==lk[i]&&!(d&&dLic(d.value)===lk[i])) note[i]='the same name at the same office, now with another licence number: taken as the same person'; });
  // a whole list speaks only for the people who came from it, never for those Tim added himself
  const now_=QT.filter(x=>!x.gone_at&&x.source===src).length, found=rid.filter(x=>x&&!x.gone_at&&x.source===src).length, from=x=>src==='tim'&&x.gone_at?'tim':x.source, pnote=[];
  if(full&&!fewer&&found*100<now_*80) throw new Error(`That batch finds only ${found} of the ${now_} ${list} on the list now, under 80 per cent, so it looks half read. Nothing was changed. Read the whole register again, or send allow_fewer if it really is that short.`);
  const did=new Map(); if(!law){ const make=(agency,office_)=>{ const p={id:uid(),agency,office:office_,company:'',source:src,first_seen:on,last_seen:on,gone_at:null,created_at:now(),updated_at:now()}; PT_.push(p); return p; };
    // no office given: left where they are when that office is that agency's, as the names stood; the last batch again, whatever it is named since
    const keep=loose.map((l,i)=>{ const s=l&&rid[i]?office(rid[i]):null; return s&&(again[i]||ofAgency(s,R[i].v.agency))?s:null; });
    // the offices named are made, or take the register's name as it is now: from their own rows only
    at.forEach((p,k)=>{ const h=R.find((r,i)=>pkey[i]===k).v, of=h.office||''; if(!p){ at.set(k,make(h.agency,of)); did.set(k,'added'); } else if(p.agency!==h.agency||p.office!==of){ Object.assign(p,{agency:h.agency,office:of}); did.set(k,'changed'); } });
    // the rest, by the names as they now are: that agency's office with no name, else its one current office, else a new one with no name
    loose.forEach((l,i)=>{ if(!l) return; const ag=R[i].v.agency, K=key(ag,''); let x=keep[i]||PT_.find(q=>rawKey(q)===K)||shownAs(K,[]), new_=false; if(!x){ const L=PT_.filter(q=>(!q.gone_at||[...at.values()].includes(q))&&ofAgency(q,ag)); if(L.length===1) x=L[0]; } if(!x){ x=make(ag,''); new_=true; }
      const e=[...at].find(([,q])=>q===x), k=e?e[0]:'#'+x.id; at.set(k,x); if(new_) did.set(k,'added'); pkey[i]=k; }); }
  const pf=law?[['name','firm'],['phone','firm_phone'],['address','firm_address'],['postal_address','firm_postal_address']]:[['company','company']];
  at.forEach((p,k)=>{ const L=R.filter((r,i)=>pkey[i]===k), val={}; pf.forEach(([f,g])=>{ const h=L.find(r=>r.v[g]); if(h) val[f]=h.v[g]; else if(!p||L.some(r=>r.clear.includes(g))) val[f]=''; });
    // the company most of its rows name (then the first by name), whatever their order; two for one office are said on the run
    let cos=[]; if(!law){ const g=new Map(); L.forEach(r=>{ const c=r.v.company; if(!c) return; const m=g.get(dCo(c))||new Map(); m.set(c,(m.get(c)||0)+1); g.set(dCo(c),m); }); const top=(a,b)=>b[1]-a[1]||dCmp(a[0],b[0]);
      cos=[...g].map(([q,m])=>[q,[...m.values()].reduce((x,y)=>x+y,0),[...m].sort(top)[0][0]]).sort(top).map(q=>q[2]); if(cos.length) val.company=cos[0]; }
    let w; if(!p){ p=Object.assign({id:uid()},val,{source:src,first_seen:on,last_seen:on,gone_at:null,created_at:now(),updated_at:now()}); PT_.push(p); at.set(k,p); w='added'; }
    else { w=p.gone_at?'back':did.get(k)||(Object.keys(val).some(f=>p[f]!==val[f])?'changed':'same'); if(w!=='same') Object.assign(p,val,{source:from(p),gone_at:null,updated_at:now()}); } P[w]++;
    if(cos.length>1) pnote.push({n:null,name:[p.agency,p.office].filter(Boolean).join(', '),note:`the rows for this office name ${cos.length} licensed companies (${cos.join('; ')}): "${cos[0]}" was used`}); });
  for(let i=0;i<n;i++){ if(nk[i]==null) continue; const v=R[i].v, clr=R[i].clear, p=place(i), blank={areas:[],property_section:false,accredited:false}, val={};
    DIR_RAW[kind].forEach(f=>{ if(f in v) val[f]=v[f]; else if(!rid[i]||clr.includes(f)) val[f]=f in blank?blank[f]:''; }); if(p) val[fkey]=p.id; else if(!rid[i]||(law&&clr.includes('firm'))) val[fkey]=null;
    let w; if(!rid[i]){ rid[i]=Object.assign({id:uid()},val,{source:src,first_seen:on,last_seen:on,gone_at:null,created_at:now(),updated_at:now()}); QT.push(rid[i]); w='added'; }
    else { const x=rid[i]; w=x.gone_at?'back':Object.keys(val).some(f=>!dEq(x[f],val[f]))?'changed':'same'; if(w!=='same') Object.assign(x,val,{source:from(x),gone_at:null,updated_at:now()}); } out[i]=w; C[w]++; }
  if(src!=='tim') rid.filter(Boolean).forEach(x=>{ x.source=src; const p=PT_.find(q=>q.id===x[fkey]); if(p) p.source=src; });   // the register lists them, so they are the register's
  rid.filter(Boolean).forEach(x=>{ if(x.last_seen<on) x.last_seen=on; const p=PT_.find(q=>q.id===x[fkey]); if(p){ if(p.last_seen<on) p.last_seen=on; if(p.gone_at){ p.gone_at=null; P.back++; } } }); [...at.values()].filter(Boolean).forEach(p=>{ if(p.last_seen<on&&[...pkey].some(k=>at.get(k)===p)) p.last_seen=on; });
  if(full){ QT.forEach(x=>{ if(!x.gone_at&&x.source===src&&!rid.includes(x)){ x.gone_at=now(); C.gone++; } }); PT_.forEach(p=>{ if(!p.gone_at&&!QT.some(x=>x[fkey]===p.id&&!x.gone_at)){ p.gone_at=now(); P.gone++; } }); }
  return {C,P,ids:rid.map(x=>x&&x.id),out,note,pnote}; }
function dirRpc(name,a,me){ if(offline()) return netFail(); if(!isAgentMe()) return bad('Agent only'); const who=me.email, keep=JSON.stringify(Object.fromEntries(DIR_T.map(t=>[t,dT(t)])));
  try{
    if(name==='agent_directory'){ const list=a.p_list, o=a.p_opts&&typeof a.p_opts==='object'?a.p_opts:{}; if(!['lawyers','agents'].includes(list)) throw new Error('Say which list: lawyers or agents'); if(String(a.p_q||'').length>200) throw new Error('That search is too long');
      const law=list==='lawyers', pk=law?'firm':'agency', words=dFold(a.p_q).split(' ').filter(Boolean), num=(x,d)=>/^[0-9]{1,6}$/.test(String(x==null?'':x))?+x:d, lim=Math.max(1,Math.min(200,num(o.limit,50))), off=num(o.offset,0);
      const hay=r=>dFold(r.name)+' '+(law?dFold(r.firm):dFold(r.agency)+' '+dFold(r.office)), L=dRead(list,o.include_gone===true).filter(r=>(!law||o.property_only!==true||r.property)&&words.every(w=>hay(r).includes(w))).sort((x,y)=>dCmp(dFold(x.name),dFold(y.name))||dCmp(x.id,y.id));
      const T=dT(law?'lawyers':'licensees'), cur=T.filter(x=>!x.gone_at), last=dT('directory_runs').filter(r=>r.list===list).reverse().sort((x,y)=>{ const w=r=>r.is_full&&r.source!=='tim'?1:0; return w(y)-w(x)||-dCmp(x.gathered_on,y.gathered_on); }).map(r=>Object.fromEntries(Object.entries(r).filter(([k])=>!/^batch_/.test(k))))[0]||null;   // the last whole register, else the last of any kind
      return ok(JSON.parse(JSON.stringify({list,total:L.length,limit:lim,offset:off,stored:{people:cur.length,gone:T.length-cur.length,places:new Set(cur.map(x=>x[pk+'_id']).filter(Boolean)).size},last,rows:L.slice(off,off+lim).map(r=>Object.assign(r,{[pk+'_people']:cur.filter(x=>x[pk+'_id']&&x[pk+'_id']===r[pk+'_id']).length}))}))); }
    if(name==='agent_directory_refresh'){ const b=a.p_batch; if(!b||typeof b!=='object'||Array.isArray(b)||b.format!=='mre.directory/1') throw new Error("That isn't a directory batch (format mre.directory/1)");
      if(!['lawyers','agents'].includes(b.list)) throw new Error('Say which list: lawyers or agents'); const reg=b.list==='lawyers'?'nzls':'rea'; if(![reg,'tim'].includes(b.source)) throw new Error(`Say where the ${b.list} came from: ${reg} or tim`);
      if(typeof b.full!=='boolean') throw new Error('Say whether the batch is the whole register (full: true or false)'); if(b.allow_fewer!=null&&typeof b.allow_fewer!=='boolean') throw new Error('allow_fewer must be true or false');
      const d=String(b.gathered_on||''); if(!/^\d{4}-\d{2}-\d{2}$/.test(d)) throw new Error('Say the day the register was read (gathered_on, YYYY-MM-DD)'); const dd=new Date(d+'T00:00:00Z'); if(isNaN(dd)||dd.toISOString().slice(0,10)!==d) throw new Error("That isn't a date: "+d);
      if(d>new Date().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'})) throw new Error(`The register can't have been read in the future (${d})`); if(!Array.isArray(b.rows)) throw new Error('The batch has no list of rows'); if(!b.rows.length) throw new Error('The batch has no rows, so nothing was changed'); if(b.rows.length>2000) throw new Error('At most 2,000 rows in one batch');
      const last=dT('directory_runs').filter(r=>r.list===b.list).map(r=>r.gathered_on).sort().pop(); if(last&&d<last) throw new Error(`That batch was read on ${d}, before the last one filed (${last}). Nothing was changed.`);
      const skipped=[], seen=new Set(), R=b.rows.map((e,i)=>{ const r=dRow(b.list,e); if(r.why) skipped.push({n:i+1,name:String((e&&e.name)||'').slice(0,200),why:r.why}); return r; });
      R.forEach((r,i)=>{ if(!r.v) return; const k=JSON.stringify([Object.keys(r.v).sort().map(f=>[f,r.v[f]]),r.clear.slice().sort()]); if(seen.has(k)){ skipped.push({n:i+1,name:r.v.name,why:'the same row is in the batch already'}); R[i]={why:'repeat'}; } else seen.add(k); });
      if(!R.some(r=>r.v)) throw new Error('None of the rows has a name, so nothing was changed');
      // the rows in one fixed order, whatever order they came in (the database's: a row as it writes one, compared letter by letter)
      const pg=o=>Array.isArray(o)?'['+o.map(pg).join(', ')+']':o&&typeof o==='object'?'{'+Object.keys(o).sort((p,q)=>p.length-q.length||dCmp(p,q)).map(k=>JSON.stringify(k)+': '+pg(o[k])).join(', ')+'}':JSON.stringify(o);
      const ord=R.map((r,i)=>({i,v:r.v&&pg(r.v),c:r.v&&pg(r.clear.sort())})).filter(q=>q.v).sort((p,q)=>dCmp(p.v,q.v)||dCmp(p.c,q.c)), at=i=>ord.findIndex(q=>q.i===i);
      // the very same rows as the last batch filed for that list: each row goes to the record it was filed to
      const bkey=JSON.stringify(ord.map(q=>[q.v,q.c])), was=dT('directory_runs').filter(r=>r.list===b.list).pop(), x=dRefresh(b.list,ord.map(q=>R[q.i]),d,b.source,b.full,b.allow_fewer===true,was&&was.batch_key===bkey?was.batch_ids:null), notes=[]; R.forEach((r,i)=>{ if(r.v) r.notes.concat(x.note[at(i)]?[x.note[at(i)]]:[]).forEach(t=>notes.push({n:i+1,name:r.v.name,note:t})); }); notes.push(...x.pnote);
      const run=Object.assign({id:uid(),list:b.list,source:b.source,gathered_on:d,is_full:b.full,allowed_fewer:b.allow_fewer===true,run_by:who,run_at:now(),rows:b.rows.length},x.C,{places:x.P,skipped,notes}); dT('directory_runs').push(Object.assign({},run,{batch_key:bkey,batch_ids:x.ids})); save();
      return ok(JSON.parse(JSON.stringify(Object.assign({},run,{outcomes:R.map((r,i)=>r.v?{n:i+1,id:x.ids[at(i)],outcome:x.out[at(i)]}:{n:i+1,outcome:'skipped'})})))); }
    const k=a.p_kind, f=a.p_field; if(!DIR_KIND[k]) throw new Error('Say what is being corrected: firm, lawyer, agency or licensee'); const r=dT(DIR_KIND[k]).find(x=>x.id===a.p_id); if(!r) throw new Error("That record isn't in the directory");
    const cur=dOpen(k,r.id,f), done=()=>{ if(cur){ cur.cleared_at=now(); cur.cleared_by=who; } }, back=()=>{ save(); return ok(JSON.parse(JSON.stringify(Object.assign(dShown(k,r),{kind:k,id:r.id})))); };
    if(name==='agent_directory_uncorrect'){ if(!cur) throw new Error('There is no correction there to take off'); done(); return back(); }
    if(!DIR_RAW[k].includes(f)) throw new Error("That field can't be corrected"); let v=a.p_value==null?null:a.p_value;
    if(['property_section','accredited'].includes(f)){ if(typeof v!=='boolean') throw new Error('That must be yes or no'); }
    else if(f==='areas'){ if(v!==null&&!Array.isArray(v)) throw new Error('The areas must be a list'); v=dAreas(v); if(v.length>60||v.some(t=>t.length>100)) throw new Error('That list of areas is too long'); }
    else { if(v!==null&&typeof v!=='string') throw new Error('That must be words'); v=dWs(v); const hi={phone:60,email:254,address:300,postal_address:300,licence_number:40}[f]||200; if(v.length>hi) throw new Error(`That is too long: ${hi} letters at most`); if(!v&&['name','agency'].includes(f)) throw new Error("A name can't be left blank");
      if(f==='email'&&v&&!dMail(v)) throw new Error("That doesn't look like an email address"); if(f==='phone'&&v&&!/[0-9]/.test(v)) throw new Error("That doesn't look like a phone number"); }
    if(!cur||!dEq(cur.value,v)){ done(); if(!dEq(v,r[f])) dT('directory_corrections').push({id:uid(),kind:k,record_id:r.id,field:f,value:v,was:r[f],was_source:r.source,was_seen:r.last_seen,set_by:who,set_at:now(),cleared_at:null,cleared_by:null}); }
    return back();
  }catch(e){ Object.assign(DB,JSON.parse(keep)); return bad(e.message); } }
// 062 SL2 (sales_runs): mirrors agent_sales_run_request/_cancel/_start/_finish/_fail/_seen and agent_sales_runs
const SLR_RPCS=['agent_sales_run_request','agent_sales_run_cancel','agent_sales_run_start','agent_sales_run_finish','agent_sales_run_fail','agent_sales_runs','agent_sales_run_seen'];
const SLR=()=>(DB.sales_runs||=[]);
const slrNow=()=>{ const t=localStorage.getItem('mockSalesNow'); return t?new Date(t):new Date(); };
const slrIso=()=>slrNow().toISOString();
const slrToday=()=>slrNow().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
const slrMonth=(d,back)=>{ let [y,m]=d.slice(0,7).split('-').map(Number); m-=back||0; while(m<1){ m+=12; y--; } return y+'-'+String(m).padStart(2,'0')+'-01'; };
const slrNext=mo=>{ let [y,m]=mo.slice(0,7).split('-').map(Number); m++; if(m>12){ m=1; y++; } return y+'-'+String(m).padStart(2,'0')+'-01'; };
function slrSweep(){ const cut=new Date(slrNow().getTime()-3*36e5).toISOString(), day=new Date(slrNow().getTime()-24*36e5).toISOString();
  SLR().forEach(r=>{ if(r.status==='running'&&r.started_at<cut){ r.status='failed'; r.finished_at=slrIso(); r.swept=true; r.error='Did not finish: it was still running 3 hours after it started.'; }
    if(r.status==='requested'&&r.requested_at&&r.requested_at<day){ r.status='cancelled'; r.finished_at=slrIso(); r.error='Not taken up within 24 hours.'; } }); }
const slrInt=(v,what,hi,need)=>{ if(v==null){ if(need) throw new Error(what+' is missing'); return null; } if(typeof v!=='number'||v!==Math.round(v)||v<0||v>hi) throw new Error(what+' must be a whole number from 0 to '+hi); return v; };
const slrNew=x=>Object.assign({id:uid(),trigger:'request',status:'requested',requested_at:null,requested_by:null,started_at:null,finished_at:null,from_month:null,to_month:null,added:null,updated:null,unchanged:null,skipped:null,photos:null,months:[],closed_month:null,closed_at:null,error:'',swept:false,seen_at:null,seen_by:null,created_at:slrIso()},x);
const slrByNew=(k)=>(x,y)=>((y[k]||y.created_at)>(x[k]||x.created_at)?1:(y[k]||y.created_at)<(x[k]||x.created_at)?-1:(y.created_at>x.created_at?1:-1));
function slrRpc(name,a,who){ const C=x=>JSON.parse(JSON.stringify(x));
  if(name==='agent_sales_run_request'){ slrSweep(); const o=SLR().filter(r=>['requested','running'].includes(r.status)).sort(slrByNew('created_at'))[0]; if(o){ save(); return C(o); }
    const r=slrNew({trigger:'request',status:'requested',requested_at:slrIso(),requested_by:who}); SLR().push(r); save(); return C(r); }
  if(name==='agent_sales_run_cancel'){ const r=SLR().find(x=>x.id===a.p_id&&x.status==='requested'); if(!r) throw new Error("Only a request that hasn't started can be cancelled"); r.status='cancelled'; r.finished_at=slrIso(); save(); return C(r); }
  if(name==='agent_sales_run_start'){ if(!['saturday','request','hand'].includes(a.p_trigger)) throw new Error('Say how the update started: saturday, request or hand'); slrSweep();
    if(SLR().some(r=>r.status==='running')){ save(); throw new Error('An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).'); }
    // 095: from last month, or from the month the last finished update reached when that is longer ago
    const tm=slrMonth(slrToday()), lm=[slrMonth(slrToday(),1),SLR().filter(x=>x.status==='finished'&&x.to_month).map(x=>x.to_month).sort().pop()||'9'].sort()[0]; let r=SLR().filter(x=>x.status==='requested').sort((x,y)=>x.created_at<y.created_at?-1:1)[0];
    if(r) Object.assign(r,{status:'running',started_at:slrIso(),from_month:lm,to_month:tm}); else { r=slrNew({trigger:a.p_trigger,status:'running',started_at:slrIso(),from_month:lm,to_month:tm}); SLR().push(r); }
    save(); return C(r); }
  if(name==='agent_sales_run_finish'){ const r=SLR().find(x=>x.id===a.p_id); if(!r) throw new Error("That update isn't on record"); if(!(r.status==='running'||(r.status==='failed'&&r.swept&&!r.seen_at&&!SLR().some(o=>o.id!==r.id&&o.started_at&&o.started_at>r.started_at)))) throw new Error("That update isn't running, so it can't be finished");   // a swept run may still finish
    const P=a.p_result; if(!P||typeof P!=='object'||Array.isArray(P)) throw new Error('The result must be an object'); if(!Array.isArray(P.months)) throw new Error('The result needs its list of months');
    const got=[], mj=P.months.map(m=>{ if(!m||typeof m!=='object'||!/^[0-9]{4}-(0[1-9]|1[0-2])$/.test(String(m.month||''))) throw new Error('Each month needs its month, written YYYY-MM');
      const mo=m.month+'-01'; if(mo<r.from_month||mo>r.to_month) throw new Error("The month "+m.month+" isn't one this update re-read"); if(got.includes(mo)) throw new Error('The month '+m.month+' is given twice'); got.push(mo);
      const tot=slrInt(m.reinz_total,'reinz_total',100000,true), lo=slrInt(m.left_out,'left_out',100000,false)||0; if(lo>tot) throw new Error("left_out can't be more than reinz_total");
      const why=String(typeof m.left_out_why==='string'?m.left_out_why:'').replace(/\s+/g,' ').trim().slice(0,300), nx=slrNext(mo), inM=d=>d>=mo&&d<nx;
      const lib=MSL().filter(s=>!s.from_comps&&((s.source||'reinz')==='reinz'||((s.field_sources||{}).price||{}).source==='reinz')&&inM(s.sold_on)).length, rem=(DB.sale_removals||[]).filter(x=>!x.restored_at&&inM(x.sold_on)).length;
      return {month:m.month,reinz_total:tot,left_out:lo,left_out_why:why,removed:rem,library_count:lib,agrees:lib===tot-lo-rem}; });
    const cnt={}; [['added',100000],['updated',100000],['unchanged',100000],['skipped',100000],['photos',1000000]].forEach(([k,hi])=>{ cnt[k]=slrInt(P[k],k,hi,false)||0; });
    const td=slrToday(), lm=slrMonth(td,1), closes=+td.slice(8,10)>7&&got.includes(lm)&&!SLR().some(o=>o.status==='finished'&&o.closed_month===lm);
    Object.assign(r,cnt,{status:'finished',finished_at:slrIso(),error:'',months:mj,closed_month:closes?lm:null,closed_at:closes?slrIso():null}); save(); return C(r); }
  if(name==='agent_sales_run_fail'){ const r=SLR().find(x=>x.id===a.p_id&&['running','requested'].includes(x.status)); if(!r) throw new Error('Only a running or requested update can be marked as failed');
    const w=String(a.p_why||'').replace(/\s+/g,' ').trim().slice(0,500); r.status='failed'; r.finished_at=slrIso(); r.error=w||'No reason was given.'; save(); return C(r); }
  if(name==='agent_sales_run_seen'){ const r=SLR().find(x=>x.id===a.p_id); if(!r) throw new Error("That update isn't on record"); r.seen_at=r.seen_at||slrIso(); r.seen_by=r.seen_by||who; save(); return C(r); }
  if(name==='agent_sales_runs'){ slrSweep(); save();
    const fin=SLR().filter(r=>r.status==='finished').sort(slrByNew('finished_at')), last=fin[0]||null, open=SLR().filter(r=>['requested','running'].includes(r.status)).sort(slrByNew('created_at'))[0]||null;
    let failed=SLR().filter(r=>r.status==='failed').sort(slrByNew('finished_at'))[0]||null; if(failed&&last&&(failed.finished_at||failed.created_at)<=last.finished_at) failed=null;
    const closed=fin.filter(r=>r.closed_month).sort((x,y)=>x.closed_month<y.closed_month?1:-1).slice(0,12).map(r=>{ const e=(r.months||[]).find(m=>m.month===r.closed_month.slice(0,7))||{};
      return {month:r.closed_month.slice(0,7),closed_at:r.closed_at,run:r.id,seen:!!r.seen_at,library_count:e.library_count??null,reinz_total:e.reinz_total??null,left_out:e.left_out??null,left_out_why:e.left_out_why||'',removed:e.removed??null,agrees:e.agrees??null}; });
    const ff=fin.map(r=>r.finished_at).sort()[0]||null;
    return C({last,open,failed,closed,first_finished_at:ff}); }
  throw new Error('unknown'); }
const SL_RPCS=['agent_sales_suburb_names','agent_sales_gaps','agent_sales_removed','agent_sale_restore','agent_sales_medians','agent_sale_past_year','agent_sales_import','agent_sales_library','agent_sale_get','agent_sale_correct','agent_property_note_add','agent_property_note_set','agent_property_note_remove','agent_comp_from_sale','agent_storage_watch','agent_storage_alert_seen','agent_storage_settings_save','agent_copy_alert_seen'].concat(SLR_RPCS);
function slRpc(name,a,me){ if(offline()) return netFail(); if(!isAgentMe()) return bad('Agent only');
  const who=me.email;
  if(name==='agent_sales_import'){ const B=a.p_batch; if(!B||typeof B!=='object'||Array.isArray(B)||B.format!=='mre.sales/1') return bad("That isn't a sales batch (format mre.sales/1)"); if(!Array.isArray(B.sales)) return bad('The batch has no list of sales'); if(B.sales.length>5000) return bad('At most 5,000 sales in one batch');
    const dSrc=(pkText(B.source,20)||'reinz').toLowerCase(); if(!SL_SRCS.includes(dSrc)) return bad('Unknown source '+dSrc); let dAt; try{ dAt=pkTs(B.gathered_at)||now(); }catch(e){ return bad(e.message); }
    // 095: dry_run does all of it, then puts everything back as it was (the database undoes its own step); sale_id says which stored sale it is
    if('dry_run' in B&&typeof B.dry_run!=='boolean') return bad('dry_run must be true or false'); const dry=B.dry_run===true, was=dry?JSON.stringify(DB):null, seen=[], UU=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    let added=0, updated=0, unchanged=0, adverts=0; const skipped=[], notes=[], ids=[], ch=[], outcomes=[], unmatched=[], onlyAds=String(B.adverts_only).toLowerCase()==='true';   // 062: each sale's outcome, in batch order
    B.sales.forEach((s,i)=>{ const part=JSON.stringify([MSL(),SCR(),PNT(),DB.for_sale_homes||[]]); try{ let sid=null; const ob=s&&typeof s==='object'&&!Array.isArray(s);
        // (the mock's own seeded sales have short ids, taken as ids too)
        if(ob&&'sale_id' in s){ if(typeof s.sale_id!=='string'||!(UU.test(s.sale_id)||MSL().some(x=>x.id===s.sale_id))) throw new Error("The sale_id isn't a stored sale's id"); sid=s.sale_id; if(seen.includes(sid)) throw new Error('That sale is in this batch twice'); seen.push(sid); }
        else if(ob&&('blanks_only' in s||'looked' in s)) throw new Error('blanks_only and looked need the sale_id of a stored sale');
        if(ob&&'blanks_only' in s&&typeof s.blanks_only!=='boolean') throw new Error('blanks_only must be true or false');
        // 091: only an advert: onto a stored sale, never a new one (095: a sale named by its id takes its advert and nothing else)
        if(sid&&(onlyAds||(slAdvertOnly(Object.fromEntries(Object.entries(s).filter(([k])=>!['sale_id','blanks_only'].includes(k))))&&!['price','sold_on','listing_id','ref','address','suburb'].some(k=>k in s)))){ const c=slAdvertNamed(s,dSrc,dAt,sid); if(c){ updated++; adverts++; } else unchanged++; ids.push(sid); outcomes.push({n:i+1,id:sid,added:false,changed:c,fields:[]}); return; }
        else if(onlyAds||slAdvertOnly(s)){ const r=slFileAdvert(s,dSrc,dAt); if(!r.id){ skipped.push({n:i+1,why:r.why}); unmatched.push(i+1); outcomes.push({n:i+1,skipped:true,why:r.why}); return; }
          if(r.changed){ updated++; adverts++; } else unchanged++; ids.push(r.id); outcomes.push({n:i+1,id:r.id,added:false,changed:r.changed,fields:[]}); return; }
        const r=slFile(s,dSrc,dAt,sid,'import'); if(r.added) added++; else if(r.changed){ updated++; ch.push(r.id); } else unchanged++; if(!(dry&&r.added)) ids.push(r.id); if(r.notes.length) notes.push({n:i+1,notes:r.notes}); outcomes.push({n:i+1,id:dry&&r.added?null:r.id,added:r.added,changed:r.changed,fields:r.fields}); }
      catch(e){ [DB.market_sales,DB.sale_corrections,DB.property_notes,DB.for_sale_homes]=JSON.parse(part); skipped.push({n:i+1,why:e.message}); outcomes.push({n:i+1,skipped:true,why:e.message}); } });
    const k=ch.length?slSync(ch):0; if(dry){ const o=JSON.parse(was); Object.keys(DB).forEach(x=>{ if(!(x in o)) delete DB[x]; }); Object.assign(DB,o); } save(); return ok({dry_run:dry,added,updated,unchanged,skipped,notes,ids,comps_updated:k,outcomes,adverts,unmatched}); }
  // 095 agent_sales_suburb_names: names that differ only by case, spaces, punctuation, St or Saint, Mount or Mt; and names first filed since
  if(name==='agent_sales_suburb_names'){ const since=a.p_since||SLR().map(r=>r.started_at).filter(Boolean).sort().pop()||new Date(Date.now()-7*864e5).toISOString(), by={}, cmp=(x,y)=>x<y?-1:x>y?1:0;
    slRead('export').forEach(r=>{ const nm=String(r.suburb||'').trim(), m=MSL().find(x=>x.id===r.id)||{}, o=by[nm]||(by[nm]={name:nm,k:rsKey(rsSub(nm)).replace(/ /g,''),sales:0,first:'9',upd:false}), c=m.created_at||''; o.sales++; if(c<o.first) o.first=c; if(!r.from_comps&&c>=since) o.upd=true; });
    const L=Object.values(by), ks=[...new Set(L.map(o=>o.k))].sort(), out=o=>({name:o.name,sales:o.sales});
    return ok({since,lookalikes:ks.map(k=>L.filter(o=>o.k===k)).filter(g=>g.length>1).map(g=>g.sort((x,y)=>(y.sales-x.sales)||cmp(x.name,y.name)).map(out)),
      new_names:L.filter(o=>o.upd&&o.first>=since&&!(DB.sale_removals||[]).some(x=>x.removed_at<since&&apOne(x.suburb).toLowerCase()===apOne(o.name).toLowerCase())).sort((x,y)=>cmp(x.name,y.name)).map(out)}); }
  // 095 agent_sales_gaps: the held sales with no bathroom count (homes) or no photos, newest first, not looked at already
  if(name==='agent_sales_gaps'){ const lim=a.p_limit===undefined?200:a.p_limit; if(!Number.isInteger(lim)||lim<1||lim>500) return bad('Ask for 1 to 500 sales'); const cmp=(x,y)=>x<y?-1:x>y?1:0;
    const L=slRead('tim').map(r=>{ const m=MSL().find(x=>x.id===r.id), lk=(m.field_sources||{}).looked||{}; return {m,b:m.bathrooms==null&&r.home&&!r.corrections.bathrooms&&!lk.bathrooms,p:!(m.photos||[]).length&&!lk.photos}; }).filter(x=>!x.m.from_comps&&(x.b||x.p))
      .sort((x,y)=>-cmp(x.m.sold_on,y.m.sold_on)||cmp(x.m.address,y.m.address)||cmp(x.m.id,y.m.id)), T=L.slice(0,lim);
    return ok({left:{sales:L.length,bathrooms:L.filter(x=>x.b).length,photos:L.filter(x=>x.p).length},months:[...new Set(T.map(x=>x.m.sold_on.slice(0,7)))],
      sales:T.map(x=>({id:x.m.id,address:x.m.address,suburb:x.m.suburb,sold_on:x.m.sold_on,price:x.m.price,needs:[x.b&&'bathrooms',x.p&&'photos'].filter(Boolean)}))}); }
  // 062 SL2: the update run's record (sales_runs); localStorage mockSalesNow stands in for the clock (the date in New Zealand decides the months)
  if(SLR_RPCS.includes(name)){ try{ return ok(slrRpc(name,a,who)); }catch(e){ return bad(e.message); } }
  if(name==='agent_sales_library'){ const f=a.p_filter&&typeof a.p_filter==='object'?a.p_filter:{}, q=String(f.q||'').trim().toLowerCase(); let subs=null;
    if(/^[0-9a-f-]{36}$/i.test(String(f.group||''))||(DB.suburb_groups||[]).some(g=>g.id===f.group)){ const g=(DB.suburb_groups||[]).find(x=>x.id===f.group); subs=g?(g.suburbs||[]).map(x=>apOne(x).toLowerCase()):[]; }
    let fd, td, lo, hi; try{ fd=pkDate(f.from,'from'); td=pkDate(f.to,'to'); lo=pkInt(f.min,0,999999999,'min'); hi=pkInt(f.max,0,999999999,'max'); }catch(e){ return bad(e.message); }
    const ty=String(f.type||'').trim().toLowerCase(), pg=Math.max(0,/^\d{1,5}$/.test(String(f.page))?+f.page:0), sz=50, cmp=(x,y)=>x<y?-1:x>y?1:0;
    const L=slRead('tim').filter(r=>(!q||apFinds(r.address+' '+r.suburb,q))&&(!subs||subs.includes(apOne(r.suburb).toLowerCase()))&&(!fd||r.sold_on>=fd)&&(!td||r.sold_on<=td)&&(lo==null||r.price>=lo)&&(hi==null||r.price<=hi)
      &&(!ty||(ty==='homes'&&r.home)||(ty==='not_homes'&&!r.home)||(ty==='sections'&&r.kind==='section')||(ty==='lifestyle'&&r.kind==='lifestyle')||(ty==='other'&&r.kind==='other')||(!['homes','not_homes','sections','lifestyle','other'].includes(ty)&&String(r.property_type).trim().toLowerCase()===ty))).sort((x,y)=>-cmp(x.sold_on,y.sold_on)||cmp(x.address,y.address)||cmp(String(x.id),String(y.id)));
    const rows=L.slice(pg*sz,pg*sz+sz).map(t=>({id:t.id,address:t.address,suburb:t.suburb,sold_on:t.sold_on,price:t.price,method:t.method,bedrooms:t.bedrooms,bathrooms:t.bathrooms,living_areas:t.living_areas,floor_m2:t.floor_m2,land_m2:t.land_m2,property_type:t.property_type,
      home:t.home,kind:t.kind,left_out:t.left_out,source:t.source,property_id:t.property_id,photo:(t.photos[0]||{}).path||null,photos_n:t.photos.length,photos_earlier:t.photos_earlier,from_comps:t.from_comps,past_year_in:t.past_year_in,corrected:Object.keys(t.corrections).sort(),notes_n:t.notes.length}));
    const types=[...new Set(MSL().map(s=>String(s.property_type||'').trim().toLowerCase()).filter(Boolean))].sort();
    return ok({stored:MSL().length,total:L.length,page:pg,size:sz,rows,groups:(DB.suburb_groups||[]).slice().sort((x,y)=>cmp(x.name,y.name)).map(g=>({id:g.id,name:g.name})),types}); }
  const saleGet=id=>{ const x=slRead('tim',[id])[0]; if(!x) return null; x.comps=(DB.appraisal_comps||[]).filter(c=>c.sale_id===id).map(c=>{ const v=(DB.appraisal_views||[]).find(y=>y.id===c.appraisal_id)||{}; return {appraisal_id:c.appraisal_id,comp_id:c.id,address:v.address,status:v.status}; }); x.ad_text=slAdvert(id); return x; };
  if(name==='agent_sale_get'){ const x=saleGet(a.p_id); return x?ok(x):bad("That sale isn't stored"); }
  if(name==='agent_sale_correct'){ const f=a.p_field; if(!SL_FIELDS.includes(f)) return bad("That field can't be corrected"); if(String(a.p_note||'').length>1000) return bad('That note is too long');
    const r=MSL().find(x=>x.id===a.p_id); if(!r) return bad("That sale isn't stored"); const k=slPk(r); let v=null; const pv=a.p_value;
    if(pv!==null&&pv!==undefined){ try{ const whole=(x,lo,hi,w)=>{ const n=pkNum(x,lo,hi,w); if(n!=null&&n!==Math.trunc(n)) throw new Error('That must be a whole number'); return n; };
        v={address:()=>slWs(pkText(pv,300)||'').trim(),suburb:()=>pkText(pv,100),method:()=>pkText(pv,100)||'',property_type:()=>pkText(pv,60)||'',ad_text:()=>pkText(pv,8000)||'',listing_id:()=>pkText(pv,200),sold_on:()=>pkDate(pv,'The date sold'),
          price:()=>whole(pv,1,999999999,'The price'),bedrooms:()=>whole(pv,0,50,'Bedrooms'),bathrooms:()=>pkDec(pv,0,50,'Bathrooms'),living_areas:()=>whole(pv,0,9,'Living areas'),floor_m2:()=>pkDec(pv,0.1,99999,'The floor area'),land_m2:()=>pkDec(pv,0.1,99999999,'The land area'),days_to_sell:()=>whole(pv,0,3650,'Days to sell')}[f]();
      }catch(e){ return bad(e.message); }
      if(v===undefined) v=null; if(['suburb','sold_on','price'].includes(f)&&v==null) return bad('A sale always has its suburb, date and price'); if(f==='address'&&v&&v.length<3) return bad('That address is too short'); }
    slCorrSet(r.id,f,(pv!==null&&pv!==undefined)?v:undefined,a.p_note,who);
    slSync(MSL().filter(x=>slPk(x)===k).map(x=>x.id)); save(); return ok(saleGet(r.id)); }
  // 054 agent_sales_medians: by kind for reports; homes always, sections and lifestyle only over two sales; non-market flagged, in no median
  if(name==='agent_sales_medians'){ const f=a.p_filter&&typeof a.p_filter==='object'?a.p_filter:{}, td=new Date().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'}); let fd, t2, subs=null;
    try{ fd=pkDate(f.from,'from')||apPastYear().from; t2=pkDate(f.to,'to')||td; }catch(e){ return bad(e.message); }
    const g=(DB.suburb_groups||[]).find(x=>x.id===f.group); if(f.group) subs=g?(g.suburbs||[]).map(x=>apOne(x).toLowerCase()):[]; else if(apSubName(f.suburb)) subs=apJoined(f.suburb).map(x=>x.toLowerCase());
    const cmp=(x,y)=>x<y?-1:x>y?1:0, S=slRead('prospects').filter(r=>r.counts&&r.sold_on>=fd&&r.sold_on<=t2&&(!subs||subs.includes(apOne(r.suburb).toLowerCase())))
      .sort((x,y)=>-cmp(x.sold_on,y.sold_on)||cmp(x.address,y.address)||cmp(String(x.id),String(y.id))), line=r=>{ const o={id:r.id,address:r.address,suburb:r.suburb,sold_on:r.sold_on,price:r.price,property_type:r.property_type,kind:r.kind,non_market:r.left_out}; return o; };
    const kinds={}; ['home','section','lifestyle','other'].forEach(k=>{ const L=S.filter(r=>r.kind===k&&!r.left_out), pr=L.map(r=>+r.price).sort((x,y)=>x-y), n=L.length; const o={n};
      if(n&&(k==='home'||(['section','lifestyle'].includes(k)&&n>2))) o.median=Math.round(n%2?pr[(n-1)/2]:(pr[n/2-1]+pr[n/2])/2); else if(k!=='home') o.sales=L.map(line); kinds[k]=o; });
    return ok({from:fd,to:t2,kinds,non_market:S.filter(r=>r.left_out).map(line),suburbs:subs}); }
  if(name==='agent_sales_removed') return ok((DB.sale_removals||[]).filter(x=>!x.restored_at).slice().sort((x,y)=>x.removed_at<y.removed_at?1:-1).map(x=>({id:x.id,address:x.address,suburb:x.suburb,sold_on:x.sold_on,price:x.price,listing_id:x.listing_id,removed_at:x.removed_at})));
  if(name==='agent_sale_restore'){ const x=(DB.sale_removals||[]).find(y=>y.id===a.p_id&&!y.restored_at); if(!x) return bad("That sale isn't on the removed list"); x.restored_at=now(); x.restored_by=who; save(); return ok({id:x.id,restored_at:x.restored_at}); }
  if(name==='agent_sale_past_year'){ if(typeof a.p_in!=='boolean') return bad('Say whether to count it'); const r=MSL().find(x=>x.id===a.p_id&&x.from_comps); if(!r) return bad('Only a sale filed from a comparable needs this'); r.past_year_in=a.p_in; save(); return ok({id:r.id,past_year_in:r.past_year_in}); }
  if(name==='agent_property_note_add'){ if(!['private','prospects'].includes(a.p_audience)) return bad('Choose who can see this note'); const body=String(a.p_body||'').trim(); if(!body) return bad('Write the note first'); if(String(a.p_body).length>4000) return bad('That note is too long');
    const r=MSL().find(x=>x.id===a.p_sale); if(!r) return bad("That sale isn't stored"); const n={id:uid(),prop_key:slPk(r),body,audience:a.p_audience,created_by:who,created_at:now(),updated_at:now(),removed_at:null,removed_by:null}; PNT().push(n); save(); return ok({id:n.id,body:n.body,audience:n.audience,created_at:n.created_at}); }
  if(name==='agent_property_note_set'){ if(a.p_audience!=null&&!['private','prospects'].includes(a.p_audience)) return bad('Choose who can see this note'); if(a.p_body!=null&&!String(a.p_body).trim()) return bad('Write the note first');
    const n=PNT().find(x=>x.id===a.p_id&&!x.removed_at); if(!n) return bad("That note isn't there"); if(a.p_body!=null) n.body=String(a.p_body).trim(); if(a.p_audience!=null) n.audience=a.p_audience; n.updated_at=now(); save(); return ok({id:n.id,body:n.body,audience:n.audience,updated_at:n.updated_at}); }
  if(name==='agent_property_note_remove'){ const n=PNT().find(x=>x.id===a.p_id&&!x.removed_at); if(!n) return bad("That note isn't there"); n.removed_at=now(); n.removed_by=who; save(); return ok({id:n.id,removed_at:n.removed_at}); }
  if(name==='agent_comp_from_sale'){ const av=(DB.appraisal_views||[]).find(v=>v.id===a.p_appraisal); if(!av) return bad('Appraisal not found'); if(av.status==='sent') return bad(SENT_MSG);
    const x=slRead('tim',[a.p_sale])[0]; if(!x) return bad("That sale isn't stored"); if(String(x.address||'').trim().length<3) return bad("That sale has no address, so it can't be a comparable");
    if(SLCP().some(c=>c.appraisal_id===av.id&&c.sale_id===x.id)) return bad('That sale is already a comparable on this appraisal');
    const pos=Math.max(0,...SLCP().filter(c=>c.appraisal_id===av.id).map(c=>c.position||0))+1;
    const n=Object.assign(compDefaults(),{id:uid(),appraisal_id:av.id,position:pos,status:'sold',address:x.address.slice(0,300),suburb:x.suburb.slice(0,100),sale_id:x.id,source:x.source,gathered_at:x.gathered_at,ad_text:slAdvert(x.id),photo_hints:[],created_at:now(),updated_at:now()});
    slCompHook(n,null); SLCP().push(n); save(); return ok({id:n.id,appraisal_id:av.id,sale_id:x.id,position:pos}); }
  if(name==='agent_storage_watch'){ slWatchCheck(); return ok(Object.assign(slUsage(),{alerts:(DB.storage_alerts||[]).filter(x=>!x.seen_at).map(x=>({id:x.id,kind:x.kind,used:x.used_bytes,limit:x.limit_bytes,pct:x.pct,raised_at:x.raised_at}))})); }
  if(name==='agent_storage_alert_seen'){ const x=(DB.storage_alerts||[]).find(y=>y.id===a.p_id&&!y.seen_at); if(!x) return bad('That alert is already done'); x.seen_at=now(); x.seen_by=who; save(); return ok({id:x.id,seen_at:x.seen_at}); }
  if(name==='agent_copy_alert_seen'){ const x=(DB.copy_alerts||[]).find(y=>y.id===a.p_id&&!y.seen_at); if(!x) return bad('That alert is already done'); x.seen_at=now(); x.seen_by=who; save(); return ok(null); }   // 080
  if(name==='agent_storage_settings_save'){ const st=SWS(); if(a.p_db_gb!=null&&!(a.p_db_gb>0)) return bad('The database limit must be more than 0 GB'); if(a.p_storage_gb!=null&&!(a.p_storage_gb>0)) return bad('The file storage limit must be more than 0 GB'); if(a.p_alert_pct!=null&&!(a.p_alert_pct>=1&&a.p_alert_pct<=100)) return bad('The alert level must be 1 to 100 per cent');
    if(a.p_plan) st.plan=String(a.p_plan).trim(); if(a.p_db_gb!=null) st.db_limit_bytes=Math.round(a.p_db_gb*1073741824); if(a.p_storage_gb!=null) st.storage_limit_bytes=Math.round(a.p_storage_gb*1073741824); if(a.p_alert_pct!=null) st.alert_pct=a.p_alert_pct;
    if(a.p_plan!=null||a.p_db_gb!=null||a.p_storage_gb!=null) st.note='Set by you.'; st.updated_at=now(); st.updated_by=who; save(); return slRpc('agent_storage_watch',{},me); }
  return bad('Unknown function'); }
function salesBucket(){ return {
  upload:(p,blob,o)=>{ logCall('up:'+SLB+':'+p); if(offline()) return netFail(); if(!isAgentMe()||String(p).split('/')[0]!=='sales') return bad('new row violates row-level security policy'); if(SO()[p]) return Promise.resolve({data:null,error:{message:'The resource already exists',statusCode:'409'}});
    const mime=(o&&o.contentType)||blob.type; if(!AM_MIME.includes(mime)) return bad('mime type '+mime+' is not supported'); SO()[p]={size:blob.size,mime,bucket:SLB}; (window.__repoBlobs||={})[p]=blob; save(); return ok({path:p}); },
  createSignedUrls:(ps)=>{ if(offline()) return netFail(); if(!isAgentMe()) return ok((ps||[]).map(p=>({path:p,signedUrl:null,error:'Object not found'}))); return ok((ps||[]).map(p=>{ const bl=(window.__repoBlobs||{})[p], o=SO()[p]; return o&&o.bucket===SLB?{path:p,signedUrl:bl?URL.createObjectURL(bl):(o.url||PNG1),error:null}:{path:p,signedUrl:null,error:'Object not found'}; })); },
  createSignedUrl:p=>{ if(offline()) return netFail(); const o=SO()[p]; if(!isAgentMe()||!o||o.bucket!==SLB) return bad('Object not found'); return ok({signedUrl:o.url||PNG1}); },
  // download (small build 1, part a): Tim's sign-in reads a library photo (policy sales_library_agent_read: is_agent()); a vendor gets nothing.
  // localStorage mockSlDownFail = a JSON list of library paths whose download fails (as a dropped signal would), for the retry tests;
  // localStorage mockSlDownLog = every path asked for, in order.
  download:async p=>{ try{ const l=JSON.parse(localStorage.getItem('mockSlDownLog')||'[]'); l.push(p); localStorage.setItem('mockSlDownLog',JSON.stringify(l)); }catch(_){}
    const dl=+localStorage.getItem('mockSlDownDelay')||0; if(dl) await new Promise(r=>setTimeout(r,dl));   // mockSlDownDelay: ms each download takes (to see a comparable mid-way)
    if(offline()) return {data:null,error:{message:'Failed to fetch'}}; const o=SO()[p]; if(!isAgentMe()||!o||o.bucket!==SLB) return {data:null,error:{message:'Object not found'}};
    try{ if((JSON.parse(localStorage.getItem('mockSlDownFail')||'[]')).includes(p)) return {data:null,error:{message:'Failed to fetch'}}; }catch(_){}
    const bl=(window.__repoBlobs||{})[p]; if(bl) return {data:bl,error:null}; const r=await fetch(o.url||PNG1); const b=await r.blob(); return {data:new Blob(o.big?[b,new Uint8Array(16000000)]:[b],{type:o.mime||b.type}),error:null}; },   // o.big: a photo over 15 MB (a test's stand-in)
  remove:()=>ok([]) }; }   // no delete policy: nothing is ever removed
function apSuburbSales(raw){ const sub=apOne(raw); if(!sub) return null; const {from,to}=apPastYear(), subs=apJoined(sub), want=new Set(subs.map(x=>x.toLowerCase())), cmp=(a,c)=>a<c?-1:a>c?1:0;
  // 054: through the one reader (Tim's corrections applied; notes for prospects only)
  return {suburb:sub,suburbs:subs,area:subs.length<2?sub:subs.slice(0,-1).join(', ')+' and '+subs[subs.length-1],from,to,rows:slRead('prospects').filter(x=>x.sold_on>=from&&x.sold_on<=to&&want.has(apOne(x.suburb).toLowerCase())&&!x.left_out&&x.home&&x.counts)
    .slice().sort((a,c)=>-cmp(a.sold_on,c.sold_on)||cmp(String(a.address||''),String(c.address||''))||(+a.price- +c.price)||cmp(String(a.id),String(c.id))).map(x=>{ const o={}; ['suburb','sold_on','price','address','bedrooms','bathrooms','floor_m2','land_m2','days_to_sell','source'].forEach(k=>{ if(x[k]!=null) o[k]=x[k]; }); return o; })}; }
function apBuildExtras(r,b,extras){ const out={}, sid=r.id;
  if(b.content.comps.length&&extras&&typeof extras==='object'&&'subject' in extras) out.subject=apSubject(extras.subject,!!(r.setup&&r.setup.showCv===true));
  const sub=String((r.setup||{}).suburb||'').trim();
  // 039: appraisal_suburb_sales, the same value Tim's live page reads (agent_appraisal_suburb_sales)
  if(apSubName(sub)) out.suburbSales=apSuburbSales(sub);
  const sp=sitePublic(siteRow());
  if(sp){ const about={}; Object.entries(sp.about||{}).forEach(([k,v])=>{ if(!['tim','agency'].includes(k)||!v||typeof v!=='object') return; const img=apSiteCopy(sid,v.image_path);
      if(img) b.paths.push({bucket:AMB,path:img}); else if(v.image_path) b.left_out.push({what:'picture',which:'your About image',why:'It couldn\'t be copied into the appraisal.'});
      const a={}; if(typeof v.heading==='string') a.heading=v.heading; if(typeof v.body==='string') a.body=v.body; if(img) a.image=img; about[k]=a; });
    const img=apSiteCopy(sid,sp.photo_path); if(img) b.paths.push({bucket:AMB,path:img}); else if(sp.photo_path) b.left_out.push({what:'picture',which:'your profile picture',why:'It couldn\'t be copied into the appraisal.'});
    const s={}; ['name','licence','phone','email'].forEach(k=>{ if(typeof sp[k]==='string') s[k]=sp[k]; }); if(img) s.photo=img; s.about=about;
    s.channels=(sp.channels||[]).filter(c=>c&&['call','text','email','form','whatsapp','messenger','discord','telegram','signal'].includes(c.key)).map(c=>({key:c.key,value:c.value||''})); out.site=s; }
  Object.assign(b.content,out); return b; }
function apBuild(r){
  let secs=(r.sections||[]).map(apSecClean).filter(Boolean); const f=r.fields||{};
  // 043: a set-up appraisal's "How I would sell it" is sealed as "Recommended marketing method", as its live page draws it
  if(r.setup&&r.setup.v) secs=secs.map(s=>s.type==='heading'&&String(s.text||'').replace(/^\s+|\s+$/g,'').toLowerCase()==='how i would sell it'?Object.assign({},s,{text:'Recommended marketing method'}):s);
  // 046: the words a set-up wrote before 1 December 2026 are sealed with the new words, as the live page draws them
  if(r.setup&&r.setup.v){ const k=t=>String(t==null?'':t).replace(/^\s+|\s+$/g,'').toLowerCase();
    const H={'my opinion of price':'The price opinion'}, PA={'whichever way you choose, you should know how each one works. my recommendation is marked.':'Whichever way you choose, you should know how each one works. The recommended method is marked.'},
      IT={'offers any time: i bring every one to you':'Offers any time: every one is brought to you'}, LB={'a mockup of how your listing could look, to show you how i would present your home. it is not live, and nothing has been advertised.':'A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.'};
    secs=secs.map(s=>s.type==='heading'&&H[k(s.text)]?Object.assign({},s,{text:H[k(s.text)]}):s.type==='para'&&PA[k(s.text)]?Object.assign({},s,{text:PA[k(s.text)]}):s.type==='list'&&Array.isArray(s.items)&&s.items.length?Object.assign({},s,{items:s.items.map(x=>typeof x==='string'&&IT[k(x)]?IT[k(x)]:x)}):s.type==='home'&&typeof s.label==='string'&&LB[k(s.label)]?Object.assign({},s,{label:LB[k(s.label)]}):s); }
  // 041: no header of its own (and not "Use my own"): the library's default, as the live page draws it
  { const dc=(DB.header_clips||[]).find(c=>c.is_default&&!c.archived_at);
    if(dc&&r.setup&&r.setup.v&&r.setup.header!=='own'&&!secs.some(s=>s.type==='header')) secs=[{type:'header',stage:1,src:'clip',clip:dc.id,kind:'video',credit:'DunedinNZ',focus:{x:50,y:50},zoom:1,bright:1,speed:0.6}].concat(secs); }
  // 049: no list of its own: the standard list at the end, as the live page draws it
  if(r.setup&&r.setup.v&&!secs.some(s=>s.type==='docs')) secs=secs.concat([apSecClean({type:'docs'})]);
  // 050: no closing panel of its own: the standard one, last
  if(r.setup&&r.setup.v&&!secs.some(s=>s.type==='closer')) secs=secs.concat([{type:'closer'}]);
  // 053: a closing panel still holding the earlier standard blurb word for word is sealed with the softer one (Tim's own words kept)
  secs=secs.map(s=>s.type==='closer'&&typeof s.feeBlurb==='string'&&s.feeBlurb.replace(/\s+/g,' ').trim()===window.APPR.CLOSER_BLURB_OLD?Object.assign({},s,{feeBlurb:window.APPR.CLOSER.feeBlurb}):s);
  // 098: and the same for the closing panel's button
  secs=secs.map(s=>s.type==='closer'&&typeof s.button==='string'&&s.button.replace(/\s+/g,' ').trim()===window.APPR.CLOSER_BUTTON_OLD?Object.assign({},s,{button:window.APPR.CLOSER.button}):s);
  const flds={}; if(Array.isArray(f.ranges)) flds.ranges=f.ranges.filter(q=>q&&typeof q==='object').map(q=>{ const o={}; ['key','option','involves','low','high'].forEach(k=>{ if(q[k]!=null) o[k]=q[k]; }); return o; }); if(typeof f.bedrooms==='string') flds.bedrooms=f.bedrooms; if(f.method&&typeof f.method==='object'){ flds.method={}; ['name','key','text'].forEach(k=>{ if(f.method[k]!=null) flds.method[k]=f.method[k]; }); }
  // 046: the recommended method's sentence exactly as the set-up wrote it, with the new words and the rest kept
  if(r.setup&&r.setup.v&&flds.method&&typeof flds.method.text==='string'){ const x=flds.method.text.trim(), W='(after the [a-z]+ open home|in (week|month) [0-9]+)';
    const R=[['^I\'d recommend a deadline sale, with offers due '+W+', once the first wave of buyers has been through\\.$','I\'d recommend a deadline sale, ','A deadline sale is recommended, '],
      ['^I\'d recommend a tender, closing '+W+', once the first wave of buyers has been through\\.$','I\'d recommend a tender, ','A tender is recommended, '],
      ['^I\'d recommend an auction '+W+', while the first wave of buyers is at its strongest\\.$','I\'d recommend an auction ','An auction is recommended '],
      ['^I\'d recommend expressions of interest, closing '+W+', so we can work with the best of the buyers on the terms\\.$','I\'d recommend expressions of interest, ','Expressions of interest are recommended, '],
      ['^I\'d recommend selling by negotiation, so buyers can make offers as soon as they are ready\\.$','I\'d recommend selling by negotiation, ','Selling by negotiation is recommended, ']];
    const m=R.find(q=>new RegExp(q[0]).test(x)); if(m) flds.method=Object.assign({},flds.method,{text:m[2]+x.slice(m[1].length)}); }
  let w=apprWording([secs,flds,r.title,r.prepared_for,r.address]); if(w) throw new Error(w);
  const chk=apStrings([secs.map(s=>{ if(s.type==='docs') return {type:'docs',titles:(s.items||[]).map(i=>i.title)}; const o=Object.assign({},s); delete o.url; delete o.asset; delete o.photos; delete o.clip; return o; }),Object.assign({},flds,{ranges:(flds.ranges||[]).map(q=>({option:q.option,involves:q.involves}))}),r.title,r.prepared_for]).find(apContact);
  if(chk) throw new Error('This wording holds a link, a phone number or an email, which don\'t belong on an appraisal: "'+chk.slice(0,80)+'". Change it on the set-up or sections screen, then send.');
  const comps=[], photos={}, paths=[], left_out=[];
  // 049 ap_docs_seal: each document frozen (a standard PDF by its versioned file, the packages by their address, a PDF on the file by its
  // path, listed with the files); anything else left out and listed
  secs=secs.map(s=>{ if(s.type!=='docs') return s; const items=[]; (s.items||[]).forEach(it=>{
    if(it.kind==='std'&&it.std==='packages') items.push(Object.assign({},it,{url:'https://packages.dunnerstunner.co.nz'}));
    else if(it.kind==='std'){ const sd=r._extras&&r._extras.stdDocs&&r._extras.stdDocs[it.std]; let fl=sd&&typeof sd.file==='string'&&/^(guides\/)?[A-Za-z0-9_-][A-Za-z0-9._-]{0,119}\.pdf$/.test(sd.file)&&!sd.file.includes('..')&&(['rea_agency','rea_sale'].includes(it.std)===sd.file.startsWith('guides/'))?sd.file:null;
      let v=fl&&typeof sd.version==='string'&&sd.version.trim().length>=1&&sd.version.trim().length<=40?sd.version.trim():null;
      if(!fl){ fl=it.std==='rea_agency'?'guides/rea-agency-agreement-guide-2022-en.pdf':it.std==='rea_sale'?'guides/rea-sale-purchase-guide-2022-en.pdf':'agreement-v3.15-26102026.pdf'; v=['rea_agency','rea_sale'].includes(it.std)?'August 2022':null; }
      items.push(Object.assign({},it,{file:fl},v?{version:v}:{})); }
    else if(it.kind==='link') items.push(it);
    // 051: a library document, as the copy of its newest version made at Send in this property's docs folder
    else if(it.kind==='lib'){ const sd=(DB.std_documents||[]).find(x=>x.id===it.lib&&!x.archived_at), vs=(DB.std_document_versions||[]).filter(x=>x.doc_id===it.lib).sort((x,y)=>y.version-x.version)[0];
      const lp='properties/'+r.property_id+'/docs/lib-'+it.lib+'-v'+(vs&&vs.version)+'.pdf';
      if(sd&&vs&&SO()[lp]){ items.push(Object.assign({},it,{version:vs.version,path:lp,bytes:vs.size_bytes})); paths.push({bucket:'property-files',path:lp}); }
      else left_out.push({what:'document',title:it.title,why:sd&&vs?'It couldn\'t be copied into the appraisal.':'It is archived in your standard documents.'}); }
    else if(it.kind==='file'){ const d=(DB.property_documents||[]).find(x=>x.id===it.doc&&x.property_id===r.property_id&&!x.archived_at&&x.bucket==='property-files'&&x.mime_type==='application/pdf'&&(typeof window!=='undefined'&&window.REPO?window.REPO.shareable(x.kind,x.source):true)&&/^properties\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/(docs|photos)\/[A-Za-z0-9._-]{1,200}$/.test(String(x.path||'')));
      if(d){ items.push(Object.assign({},it,{path:d.path},d.size_bytes!=null?{bytes:d.size_bytes}:{})); paths.push({bucket:'property-files',path:d.path}); }
      else left_out.push({what:'document',title:it.title,why:'It isn\'t a PDF on the property file that can be shared any more.'}); } });
    return Object.assign({},s,{items}); });
  // 065: sold and for-context first, then listed, each in position, created_at, id order; a listed one's days on the market fixed now
  const domAt=r.prepared_on?String(r.prepared_on).slice(0,10):new Date().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'}), dayN=d=>{ const m=/^(\d{4})-(\d{2})-(\d{2})/.exec(String(d||'')); return m?Date.UTC(+m[1],+m[2]-1,+m[3])/864e5:null; };
  (DB.appraisal_comps||[]).filter(c=>c.appraisal_id===r.id&&c.shown!==false).sort((a,b)=>((a.status==='listed')-(b.status==='listed'))||((a.position||0)-(b.position||0))||(String(a.created_at||'')<String(b.created_at||'')?-1:String(a.created_at||'')>String(b.created_at||'')?1:0)||(String(a.id)<String(b.id)?-1:String(a.id)>String(b.id)?1:0)).forEach(c=>{
    w=apprWording([c.address,c.suburb||'',c.method||'',c.agency||'']); if(w) throw new Error('The comparable at '+c.address+': '+w);
    let cmp=null; if(c.compare_ticked&&String(c.compare_text||'').trim()){ w=apprWording(c.compare_text); if(w) throw new Error('How '+c.address+' compares: '+w); if(apContact(c.compare_text)) throw new Error('How '+c.address+' compares holds a link, a phone number or an email. Change it on the Comparables screen, then send.'); cmp=c.compare_text; }
    let ad=null; if(!c.ad_hidden&&String(c.ad_text||'').trim()){ if(apprWording(c.ad_text)) left_out.push({what:'advertisement',comp:c.address,why:apprWording(c.ad_text)}); else if(apContact(c.ad_text)) left_out.push({what:'advertisement',comp:c.address,why:'It holds a link, a phone number or an email.'}); else ad=c.ad_text; }
    const o={id:c.id,position:c.position,status:c.status,address:c.address,suburb:c.suburb||undefined,price:c.price,sold_on:c.sold_on,listed_on:c.listed_on,method:c.method||undefined,days_to_sell:c.days_to_sell,...(c.status==='listed'?(()=>{ const d=c.days_on_market!=null?c.days_on_market:c.listed_on?Math.max(0,Math.round(dayN(domAt)-dayN(c.listed_on))):null; return d==null?{}:{days_on_market:d,days_at:domAt}; })():{}),bedrooms:c.bedrooms,bathrooms:c.bathrooms,living_areas:c.living_areas,floor_m2:c.floor_m2,land_m2:c.land_m2,cv:c.cv,agency:c.agency||undefined,sold_by_tim:!!c.sold_by_tim,ad_text:ad,compare_text:cmp,compare_ticked:cmp!=null,
      // 066: the step only with sealed wording, and only when set; the chips (compare_lifted, compare_held) are never sealed
      compare_step:cmp!=null&&Number.isInteger(c.compare_step)?c.compare_step:null,ring:c.ring,distance_m:c.distance_m,shown:true};
    Object.keys(o).forEach(k=>{ if(o[k]==null) delete o[k]; }); comps.push(o);
    (DB.appraisal_media||[]).filter(m=>m.comp_id===c.id).sort((a,b)=>(+!!b.cover-+!!a.cover)||((a.position||0)-(b.position||0))||(String(a.created_at||'')<String(b.created_at||'')?-1:String(a.created_at||'')>String(b.created_at||'')?1:0)||(String(a.id)<String(b.id)?-1:String(a.id)>String(b.id)?1:0)).forEach(m=>{ (photos[c.id]||=[]).push({path:m.path,cover:!!m.cover}); paths.push({bucket:AMB,path:m.path}); }); });
  // the market report: only the area and the twelve months it draws (market-core.js pickArea and lastYear), through the reader (064)
  let months=[]; if(r.setup&&r.setup.market===true){ const MM=DB.market_months||[], area=window.MKT?window.MKT.pickArea(MM,(r.setup||{}).marketArea||''):'';
    if(area){ const ix=d=>{ const x=/^(\d{4})-(\d{2})/.exec(String(d)); return x?+x[1]*12+(+x[2]-1):null; }, rows=MM.filter(m=>m.area===area), hi=Math.max(...rows.map(m=>ix(m.month)));
      months=mktReportMonths(area).filter(m=>ix(m.month)>=hi-11); } }
  const assets={}, aids=secs.filter(s=>(s.type==='header'&&s.src==='asset')||s.type==='intro').map(s=>s.asset);
  (DB.appraisal_assets||[]).filter(x=>x.appraisal_id===r.id&&aids.includes(x.id)).forEach(x=>{ assets[x.id]={bucket:x.bucket,path:x.path,mime:x.mime_type,kind:x.kind,role:x.role}; if(x.size_bytes!=null) assets[x.id].bytes=x.size_bytes; if(x.still_path) assets[x.id].still_path=x.still_path; paths.push({bucket:x.bucket,path:x.path}); if(x.still_path) paths.push({bucket:AMB,path:x.still_path}); });
  // 041 ap_clip_copy: a library clip's byte-for-byte copy made at Send in the appraisal's own header folder; not there: left out, listed
  Array.from(new Set(secs.filter(s=>s.type==='header'&&s.src==='clip'&&UUIDX.test(String(s.clip||''))).map(s=>s.clip))).forEach(cid=>{
    const base='appraisals/'+r.id+'/header/library-'+cid, v=SO()[base+'.mp4'], st=SO()[base+'.jpg'];
    if(!(DB.header_clips||[]).some(c=>c.id===cid)||!v||v.bucket!==AVB){ left_out.push({what:'header',why:'The header clip from your library couldn\'t be copied into the appraisal.'}); return; }
    assets[cid]={bucket:AVB,path:base+'.mp4',mime:'video/mp4',kind:'video',role:'header'}; { const hc=(DB.header_clips||[]).find(c=>c.id===cid); if(hc&&hc.size_bytes!=null) assets[cid].bytes=hc.size_bytes; } paths.push({bucket:AVB,path:base+'.mp4'});
    if(st&&st.bucket===AMB){ assets[cid].still_path=base+'.jpg'; paths.push({bucket:AMB,path:base+'.jpg'}); } });
  const home={}, hids=[].concat(...secs.filter(s=>s.type==='home').map(s=>s.photos||[]));
  (DB.property_documents||[]).filter(d=>d.property_id===r.property_id&&hids.includes(d.id)&&d.kind==='Photo'&&!d.archived_at&&d.bucket==='property-files'&&/^image\//.test(d.mime_type||'')).forEach(d=>{ home[d.id]={path:d.path}; if(d.room) home[d.id].room=d.room; paths.push({bucket:'property-files',path:d.path}); });
  const reviews=[]; const rs=secs.find(s=>s.type==='reviews'); if(rs){ const max=Math.max(1,Math.min(12,+rs.max||6));
    (DB.tim_reviews||[]).filter(v=>v.ticked&&!v.removed_at&&v.rating>=1&&v.rating<=5).sort((a,b)=>a.reviewed_on<b.reviewed_on?1:-1).forEach(v=>{ if(reviews.length>=max) return; if(apprWording([v.body||'',v.reviewer])||apContact(v.body)){ left_out.push({what:'review',reviewer:v.reviewer,why:'It mentions a fee or "as is", or holds a link, a phone number or an email.'}); return; }
      const o={id:v.id,reviewer:v.reviewer,rating:v.rating,reviewed_on:v.reviewed_on,ticked:true}; if(v.body) o.body=v.body; if(/^https:\/\/\S+$/.test(v.url||'')) o.url=v.url; reviews.push(o); }); }
  return {content:{v:1,look:14,title:r.title,address:r.address,prepared_for:r.prepared_for,prepared_on:r.prepared_on,kind:r.kind,sections:secs,fields:flds,setup:{v:1,market:!!(r.setup&&r.setup.market===true),marketArea:String((r.setup||{}).marketArea||'')},comps,photos,months,assets,homePhotos:home,reviews},paths,left_out}; }
// 037 appraisal_tim_reach: how to reach Tim in words, as a contact's switches allow ('' with every way off)
function apTimReachM(st){ st=st||{}; const k=(Array.isArray(st.channels)?st.channels:[]).filter(c=>c&&typeof c==='object').map(c=>c.key), ph=String(st.phone||'').trim(), em=String(st.email||'').trim();
  if(ph&&k.includes('call')&&k.includes('text')) return 'Call or text Tim on '+ph; if(ph&&k.includes('call')) return 'Call Tim on '+ph; if(ph&&k.includes('text')) return 'Text Tim on '+ph;
  return em&&k.includes('email')?'Email Tim at '+em:''; }
function apRpc(name,a,me){ if(offline()) return bad('Failed to fetch');
  try{ const l=JSON.parse(localStorage.getItem('mockApCalls')||'[]'); l.push({name,a}); localStorage.setItem('mockApCalls',JSON.stringify(l)); }catch(_){}
  const c=v=>JSON.parse(JSON.stringify(v)), em=apEmail();
  try{
  if(name.startsWith('agent_')){ if(!isAgentMe()) return bad('Agent only');
    const AP_REACH_OFF='Your contact line ({{reach}}) is in your wording, but Call, Text and Email are all switched off. Turn one on in your settings, or take {{reach}} out.';
    const apReachOff=st=>{ st=st||{}; const ch=Array.isArray(st.channels)?st.channels:[], has=k=>ch.some(c=>c&&typeof c==='object'&&k.includes(c.key));
      return !((String(st.phone||'').trim()&&has(['call','text']))||(String(st.email||'').trim()&&has(['email']))); };
    if(name==='agent_appraisal_send'){ const r=(DB.appraisal_views||[]).find(v=>v.id===a.p_id); if(!r) return bad('Appraisal not found');
      if(r.status==='sent') return bad('This appraisal has already been sent. To change it, make an updated version'); if(!(r.setup&&r.setup.v)) return bad('Only an appraisal written from its set-up page can be sent');
      if(!r.property_id) return bad('This appraisal isn\'t on a property file, so there is no one to send it to'); if(!Array.isArray((r.fields||{}).ranges)||!r.fields.ranges.length) return bad('Add your price range on the set-up page first');
      const list=(a.p_recipients||[]); if(!list.length) return bad('Choose who it goes to'); if(list.length>10) return bad('At most 10 people at once');
      const rec=[], ems=[], p=PT().find(x=>x.id===r.property_id)||{};
      for(const e0 of list){ const e=String(e0||'').trim().toLowerCase(); if(!e||ems.includes(e)) continue;
        const pp=PP().filter(x=>x.property_id===r.property_id&&['owner','contact'].includes(x.role||'owner')&&x.email&&x.email.toLowerCase()===e).sort((x,y)=>x.position-y.position)[0];
        const pl=pp?null:(DB.prelistings||[]).filter(l=>l.property_id===r.property_id&&l.status!=='closed'&&(!p.cycle_at||l.created_at>=p.cycle_at)&&String(l.contact_email||'').toLowerCase()===e)[0];
        if(!pp&&!pl) return bad(e+' isn\'t an owner or contact on this property. Add them to the property file first');
        const nm=pp?((pp.pref_name||'').trim()||(pp.legal_name||'').trim()):(pl.contact_name||'').trim(); ems.push(e); rec.push(nm?{email:e,name:nm}:{email:e}); }
      if(!rec.length) return bad('Choose who it goes to'); if(!String(a.p_subject||'').trim()) return bad('Add a subject');
      if(!String(a.p_body||'').includes('[the appraisal link]')) return bad('Keep [the appraisal link] in the email: it becomes their link when it goes');
      const w=apprWording([a.p_subject,a.p_body]); if(w) return bad('The email: '+w); if(/\[Tim to [^\]]*\]/.test(a.p_body)) return bad('Fill or delete the marked blanks in the email first');
      // 074: valid until the date sent (a New Zealand day after today, at most 12 months away), or six weeks from today when none is sent
      const nzd=apNzDay(Date.now()), xv=a.p_extras; let vd=apDayOn(nzd,42);
      if(xv&&typeof xv==='object'&&!Array.isArray(xv)&&'validUntil' in xv){ const u=xv.validUntil; if(typeof u!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(u)||isNaN(Date.parse(u+'T00:00:00Z'))||apDayOn(u,0)!==u) return bad('Choose the date this appraisal is valid until');
        if(u<=nzd) return bad('The valid until date has to be after today. Choose a later date'); if(u>apYearOn(nzd)) return bad('The valid until date can be at most 12 months away. Choose an earlier date'); vd=u; }
      // 092: "What's changed" (an updated version only), and the live shares ticked
      const xo=xv&&typeof xv==='object'&&!Array.isArray(xv)?xv:{}; let chg=''; if('whatChanged' in xo){ if(typeof xo.whatChanged!=='string') return bad('What\'s changed couldn\'t be read. Type it again'); chg=xo.whatChanged.trim(); if(chg.length>1500) return bad('Keep "What\'s changed" under 1,500 characters');
        const wc=apprWording([chg]); if(wc) return bad('What\'s changed: '+wc); if(apContact(chg)) return bad('What\'s changed holds a link, a phone number or an email, which don\'t belong on an appraisal'); }
      const shs=[...new Set(Array.isArray(xo.shares)?xo.shares:[])]; if(shs.length>20) return bad('That\'s too many people at once'); if(shs.some(x=>typeof x!=='string'||!UUIDX.test(x))) return bad('Choose again who it is shared with');
      let b; try{ b=apBuildExtras(r,apBuild(Object.assign({},r,{_extras:a.p_extras})),a.p_extras); }catch(e){ return bad(e.message); }
      // 095: the advertisement being sealed never holds the contact line
      if((b.content.sections||[]).some(x=>x&&x.type==='home'&&x.ad&&JSON.stringify(x.ad).includes('{{reach}}'))) return bad('The mockup advertisement holds your contact line ({{reach}}). The advertisement doesn\'t say how to reach you. Open Sections, end it with a call to action such as "Contact '+(String((b.content.site||{}).name||'').trim().split(/\s+/)[0]||'me')+', today.", save, then send.');
      if(localStorage.getItem('mockApOld')!=='1') b.content.valid_until=vd; delete b.content.whats_changed; if(chg&&APS().some(x=>x.chain_id===apChain(r.id))) b.content.whats_changed=chg;   // localStorage mockApOld = '1': sent as before 074, with no valid until (an old copy, sealed as it was)
      // 037 appraisal_reach_off: {{reach}} in the sealed sections, figures, comparables (ticked comparison text) or set-up while the
      // sealed contact has no way to reach Tim
      if(apReachOff(b.content.site)&&JSON.stringify([b.content.sections,b.content.fields,b.content.comps,r.setup]).includes('{{reach}}')) return bad(AP_REACH_OFF);
      if(JSON.stringify(b.content).length>+(localStorage.getItem('mockApMaxContent')||2000000)) return bad('This appraisal is too long to send (its wording is over 2 MB). Shorten or remove some sections, then send again');
      const chain=apChain(r.id), ver=APS().filter(s=>s.chain_id===chain).reduce((m,s)=>Math.max(m,s.version),0)+1;
      // never an empty entry; a listed file missing from storage stops the send, named
      const pths=b.paths.filter(p=>p&&p.bucket&&p.path), miss=pths.find(p=>!SO()[p.path]);
      if(miss) return bad('A file in this appraisal is missing: '+String(miss.path).replace(/^.*\//,'')+'. Upload it again or take it out, then send again');
      const sealedAt=new Date(Date.now()).toISOString(), files=pths.map(p=>({bucket:p.bucket,path:p.path,size:SO()[p.path].size??null,etag:null}));
      const s={id:uid(),appraisal_id:r.id,chain_id:chain,property_id:r.property_id,version:ver,content:b.content,paths:pths,recipients:rec,left_out:b.left_out,sent_by:me.email,sent_at:sealedAt,sealed_at:sealedAt,files,seal_sha256:apSealOf(ver,sealedAt,b.content,files,rec,me.email)}; APS().push(s);
      const m={id:uid(),snapshot_id:s.id,to_addr:ems,subject:String(a.p_subject).trim(),body:a.p_body,status:'queued',sent_at:null,error:null,made_by:me.email,made_at:now()}; APM().push(m);
      APE().push({id:APE().length+1,snapshot_id:s.id,chain_id:chain,property_id:r.property_id,kind:'sent',actor:me.email,at:now(),detail:{version:ver,to:rec.length},notified_at:now(),seen_at:now(),seen_by:me.email});
      const sm=[]; shs.forEach(id=>{ const n=NSH().find(x=>x.id===id&&x.kind==='appraisal'&&x.subject_id===chain&&nsLive(x)); if(!n||!apOwnerOk(s,n.shared_by_email)) return; n.copies=n.copies.concat(s.id); if(ASM().some(m=>m.kind==='updated'&&m.snapshot_id===s.id&&m.to_email===n.person_email)) return; sm.push(nsMail('updated',s,{share_id:n.id,to_email:n.person_email,to_name:n.person_name})); });   // 092
      r.status='sent'; r.updated_at=now(); save(); return ok({snapshot_id:s.id,chain_id:chain,version:ver,mail_id:m.id,recipients:rec,left_out:b.left_out,share_mail_ids:sm}); }
    // 092: Tim shares it for a seller; withdraws every version sent so far; the sharing emails' check
    if(name==='agent_appraisal_share'){ const s=APS().find(x=>x.id===a.p_snapshot); if(!s) return bad('Not found'); if(apWithdrawn(s)) return bad('You withdrew this appraisal. Send an updated version first'); if(!apOwnerOk(s,a.p_for)) return bad('Choose one of the owners you sent this version to');
      if(APS().some(x=>x.chain_id===s.chain_id&&x.version>s.version&&apOwnerOk(x,a.p_for))) return bad('There\'s a newer version of this appraisal. Share that one'); return nsMake(s,String(a.p_for),a,true); }
    if(name==='agent_appraisal_shares_open'){ if(localStorage.getItem('mockSharesOpenFail')==='1') return bad('offline'); return ok(Object.fromEntries(NSH().filter(n=>n.kind==='appraisal'&&n.subject_id===a.p_chain&&nsLive(n)).map(n=>[n.id,nsOpens(n)]))); }
    if(name==='agent_named_shares_file'){ let k=0; NSH().filter(n=>!n.filed_at).forEach(n=>{ nsFile(n); k++; }); save(); return ok(k); }
    if(name==='agent_share_mail_unstick'){ const m=ASM().find(x=>x.id===a.p_id&&x.status==='sending'); if(!m) return bad('That email isn\'t waiting on a check'); m.status='failed'; m.error='Checked by Tim: it did not arrive'; save(); return ok(null); }
    if(name==='agent_appraisal_withdraw'){ const s=APS().filter(x=>x.chain_id===a.p_chain).sort((x,y)=>y.version-x.version)[0]; if(!s) return bad('Only a sent appraisal can be withdrawn'); if(s.version!==a.p_version) return bad('There\'s a newer version of this appraisal. Look at that one first'); if(apWithdrawn(s)) return bad('You have already withdrawn this appraisal');
      if(!['market','property','sellers','business','other'].includes(a.p_reason)) return bad('Choose what has changed'); const msg=String(a.p_message||'').trim(); if(!msg) return bad('Add what to tell them'); if(msg.length>1500) return bad('Keep what you tell them under 1,500 characters'); if(String(a.p_private||'').length>2000) return bad('Keep your private note under 2,000 characters');
      const w=apprWording([msg]); if(w) return bad('What to tell them: '+w); const ags=[...new Set(a.p_agreements||[])], G=ags.map(id=>(DB.agreements||[]).find(g=>g.id===id));
      for(const g of G){ if(!g||g.property_id!==s.property_id) return bad('That agreement isn\'t on this property'); if(!['draft','sent','parked'].includes(g.status)||(DB.agreement_people||[]).some(p=>p.agreement_id===g.id&&p.signed_at)) return bad('The agreement has been signed, so it stays as it is. Untick it, then withdraw the appraisal'); }
      const held=[]; (DB.prelistings||[]).filter(l=>l.property_id===s.property_id&&['price','method','marketing'].some(k=>k in (l.appraisal||{}))&&(l.appraisal.from_appraisal===s.chain_id||String(l.appraisal.link||'').startsWith('https://packages.dunnerstunner.co.nz/onboarding/?appraisal='+s.chain_id)||(l.appraisal_id&&apChain(l.appraisal_id)===s.chain_id))).forEach(l=>{ held.push({prelisting_id:l.id,appraisal:c(l.appraisal)}); l.appraisal=Object.assign({},l.appraisal,{withdrawn:true}); ['price','method','marketing'].forEach(k=>delete l.appraisal[k]); });
      const tell={}; NSH().filter(n=>n.subject_id===s.chain_id&&n.copies.some(id=>apShareOf(APS().find(x=>x.id===id),false,n.person_email)===n)).forEach(n=>{ tell[n.person_email]=n.person_name; });
      APS().filter(x=>x.chain_id===s.chain_id&&!apWithdrawn(x)).sort((x,y)=>x.version-y.version).forEach(x=>(x.recipients||[]).forEach(r=>{ if(apOwnerOk(x,r.email)) tell[r.email]=r.name||''; }));
      const W={id:uid(),chain_id:s.chain_id,property_id:s.property_id,snapshot_id:s.id,up_to_version:s.version,reason:a.p_reason,message:msg,private_note:String(a.p_private||'').trim(),agreements:ags,held,withdrawn_by:me.email,withdrawn_at:now()}; APW().push(W);
      G.forEach(g=>{ const was=g.status; g.status='draft'; if(String((g.config||{}).apprUrl||'').startsWith('https://packages.dunnerstunner.co.nz/onboarding/?appraisal='+s.chain_id+'&v=')){ g.config=Object.assign({},g.config); delete g.config.apprUrl; }
        DB.agreement_people.filter(p=>p.agreement_id===g.id&&!p.signed_at).forEach(p=>{ p.user_id=null; }); (DB.lawyer_links||[]).filter(l=>l.agreement_id===g.id).forEach(l=>{ l.expires_at=now(); });
        DB.agreement_events.push({id:uid(),agreement_id:g.id,at:now(),actor:me.email,kind:'taken_back',detail:{was,why:'The appraisal was withdrawn',withdrawal_id:W.id}}); });
      const ids=Object.keys(tell).sort().map(e=>nsMail('withdrawn',s,{withdrawal_id:W.id,to_email:e,to_name:tell[e]})); apEvent(s,'withdrawn',me.email,{version:s.version,reason:a.p_reason,told:ids.length,taken_back:ags.length},true); save(); return ok({withdrawal_id:W.id,mail_ids:ids,taken_back:ags}); }
    if(name==='agent_appraisal_new_version'){ const r=(DB.appraisal_views||[]).find(v=>v.id===a.p_id); if(!r) return bad('Appraisal not found');
      if(r.status!=='sent') return bad('Only a sent appraisal is updated this way. This one can still be changed as it is'); const chain=apChain(r.id);
      const newest=APS().filter(s=>s.chain_id===chain).sort((x,y)=>y.version-x.version)[0]; if(!newest||newest.appraisal_id!==r.id) return bad('There is a newer version of this appraisal. Update that one');
      const ex=APV().filter(v=>v.chain_id===chain).map(v=>(DB.appraisal_views||[]).find(x=>x.id===v.appraisal_id)).find(x=>x&&x.status!=='sent');
      if(ex) return ok({appraisal_id:ex.id,existing:true,comps:[],media:[],assets:[]});
      // the draft never names the sent version's header or video; setup.copyPending lists what is still to copy
      const su=c(r.setup||{}); if(su.headerOpt&&typeof su.headerOpt==='object') delete su.headerOpt.asset; const introWas=su.intro; delete su.intro; delete su.copyPending;
      const n={id:uid(),property_id:r.property_id,title:r.title,address:r.address,prepared_for:r.prepared_for,prepared_on:null,status:'draft',sections:c(r.sections||[]).filter(s=>!(s&&(s.type==='intro'||(s.type==='header'&&s.src==='asset')))),fields:c(r.fields),setup:su,kind:r.kind,private_notes:r.private_notes,created_by:me.email,created_at:now(),updated_at:now()};
      avSort(n); DB.appraisal_views.push(n); APV().push({appraisal_id:n.id,previous_id:r.id,chain_id:chain,made_by:me.email,made_at:now()});
      const map=[]; (DB.appraisal_comps||[]).filter(x=>x.appraisal_id===r.id).sort((a,b)=>(a.position||0)-(b.position||0)).forEach(x=>{ const y=Object.assign(c(x),{id:uid(),appraisal_id:n.id,created_at:now(),updated_at:now(),created_by:me.email}); fsCompHook(y,null); DB.appraisal_comps.push(y); map.push({from:x.id,to:y.id}); });
      const media=(DB.appraisal_media||[]).filter(m=>m.appraisal_id===r.id&&m.comp_id).sort((a,b)=>(a.position||0)-(b.position||0)).map(m=>({from:m.path,comp:(map.find(z=>z.from===m.comp_id)||{}).to}));
      const hs=(r.setup||{}).headerOpt||{}, is=(r.setup||{}).intro||{};
      const assets=(DB.appraisal_assets||[]).filter(x=>x.appraisal_id===r.id&&((x.role==='header'&&hs.asset===x.id)||(x.role==='intro'&&is.asset===x.id))).map(x=>({id:x.id,role:x.role}));
      n.setup.copyPending={media,assets,intro:introWas===undefined?null:introWas};
      save(); return ok({appraisal_id:n.id,existing:false,comps:map,media,assets}); }
    if(name==='agent_appraisal_seal_check'){ const s=APS().find(x=>x.id===a.p_snapshot); if(!s) return bad('Not found'); const txt=apSealText(s.version,s.sealed_at,s.content,s.files,s.recipients,s.sent_by), nowSha=window.SIGN.sha256Hex(txt);
      const chg=(s.files||[]).filter(f=>{ const o=SO()[f.path]; return !o||(o.size??null)!==(f.size??null); }).map(f=>({bucket:f.bucket,path:f.path,status:SO()[f.path]?'changed':'gone'}));
      return ok({ok:nowSha===s.seal_sha256,stored:s.seal_sha256,computed:nowSha,version:s.version,sealed_at:s.sealed_at,expires_at:apEnds(s).toISOString(),files:c(s.files),files_ok:!chg.length,files_changed:chg,seal_text:txt}); }
    // Done on the Needs you expiry item: once per version, seen and notified at once
    if(name==='agent_appraisal_expiry_done'){ const s=APS().find(x=>x.id===a.p_snapshot); if(!s) return bad('Not found'); if(APE().some(e=>e.snapshot_id===s.id&&e.kind==='expiry_done')) return ok(false);
      APE().push({id:APE().length+1,snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,kind:'expiry_done',actor:me.email,at:now(),detail:{version:s.version},notified_at:now(),seen_at:now(),seen_by:me.email}); save(); return ok(true); }
    if(name==='agent_appraisal_events_seen'){ let n=0; APE().forEach(e=>{ if((a.p_ids||[]).includes(e.id)&&!e.seen_at){ e.seen_at=now(); e.seen_by=me.email; n++; } }); save(); return ok(n); }
    if(name==='agent_appraisal_mail_unstick'){ const m=APM().find(x=>x.id===a.p_mail&&x.status==='sending'); if(!m) return bad('That email isn\'t waiting on a check'); m.status='failed'; m.error='Checked by Tim: it did not arrive'; save(); return ok(null); }
  }
  if(!S||!S.user) return bad('permission denied for function '+name);
  // 092: the newest of a person's own, else shared with them, else closed to them (its notice only)
  const byVer=(x,y)=>y.version-x.version, closedTo=x=>apWithdrawn(x)&&(apOwnerOk(x,em)||!!apShareOf(x,true)), best=ch=>{ const L=APS().filter(x=>x.chain_id===ch).sort(byVer); return L.find(apVendorOk)||L.find(x=>apShareOf(x))||L.find(closedTo)||null; };
  const newestFor=ch=>apNewest(ch)||APS().filter(x=>x.chain_id===ch&&apShareOf(x)).sort(byVer)[0]||null;
  if(name==='vendor_appraisals_mine'){ return ok([...new Set(APS().map(s=>s.chain_id))].map(best).filter(Boolean).sort((x,y)=>x.sent_at<y.sent_at?1:-1).map(s=>{ const o={chain_id:s.chain_id,snapshot_id:s.id,address:s.content.address,version:s.version,sent_at:s.sent_at}; if(!apVendorOk(s)){ const n=apShareOf(s); if(n) o.shared_by=n.shared_by_name; else o.withdrawn=true; } return o; })); }
  if(name==='vendor_appraisal_read'){ const chain=apChain(a.p_id), exact=APS().find(x=>x.id===a.p_id); let s=exact||(a.p_version!=null?APS().find(x=>x.chain_id===chain&&x.version===a.p_version):best(chain));
    if(!s) return bad('Not found'); const sh=apVendorOk(s)?null:apShareOf(s), role=apVendorOk(s)?'seller':sh?'shared':apWithdrawn(s)&&(exact||a.p_version!=null)&&apSignedOk(s)?'signed':null;
    if(!role&&!closedTo(s)) return bad('Not found'); let ev=null; const nw0=newestFor(s.chain_id), nw=nw0||s;
    if(!role){ const w=APW().filter(x=>x.chain_id===s.chain_id&&x.up_to_version>=s.version).sort((x,y)=>x.up_to_version-y.up_to_version)[0], sv=APS().filter(x=>x.chain_id===s.chain_id&&apWithdrawn(x)&&apSignedOk(x)).sort(byVer)[0];
      return ok({withdrawn:true,snapshot_id:s.id,chain_id:s.chain_id,version:s.version,address:s.content.address,message:w.message,withdrawn_at:w.withdrawn_at,signed_version:sv?sv.version:null,event_id:null,asked:APE().some(e=>e.snapshot_id===s.id&&e.kind==='update_asked'&&e.actor===em),newest:nw0?{snapshot_id:nw0.id,version:nw0.version,sent_at:nw0.sent_at}:null}); }
    // 070: one 'opened' row per visit: none when this person has one on the same appraisal (any version) in the last hour; detail
    // {version, visit} (visit: their earlier 'opened' rows on it, plus one). The clock is the page's (page.clock in the tests).
    const mineOpen=APE().filter(e=>e.chain_id===s.chain_id&&e.kind==='opened'&&e.actor===em);
    if(!mineOpen.some(e=>Date.parse(e.at)>Date.now()-36e5)){ ev=APE().length+1; APE().push({id:ev,snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,kind:'opened',actor:em,at:now(),detail:Object.assign({version:s.version,visit:mineOpen.length+1},sh?nsWho(sh):{}),notified_at:null,seen_at:null}); }
    const plan=role!=='seller'?null:APP().find(p=>p.chain_id===s.chain_id&&p.email===em&&!p.superseded_at);
    const pl=role!=='seller'?null:(DB.prelistings||[]).filter(l=>l.property_id===s.property_id&&l.status!=='closed'&&String(l.contact_email||'').toLowerCase()===em&&l.appraisal_id&&apChain(l.appraisal_id)===s.chain_id)[0];
    save(); return ok({snapshot_id:s.id,chain_id:s.chain_id,version:s.version,sent_at:s.sent_at,sealed_at:s.sealed_at,seal_sha256:s.seal_sha256,expires_at:apEnds(s).toISOString(),content:c(s.content),plan:plan?c(plan.plan):null,prelisting_id:pl?pl.id:null,event_id:ev,
      asked:APE().some(e=>e.snapshot_id===s.id&&e.kind==='update_asked'&&e.actor===em),newest:{snapshot_id:nw.id,version:nw.version,sent_at:nw.sent_at,expires_at:apEnds(nw).toISOString()},
      role,earlier:APS().filter(x=>x.chain_id===s.chain_id&&x.version<s.version&&apReaderOk(x)).sort(byVer).map(x=>({version:x.version,sealed_at:x.sealed_at})),
      shared:sh?{name:sh.person_name,by:sh.shared_by_name,until:nsUntil(sh),asked:APE().filter(e=>e.kind==='change_asked'&&e.chain_id===s.chain_id&&e.actor===em).map(e=>({at:e.at,text:e.detail.text}))}:null}); }
  // ── 092: a seller shares, sees who can see it, stops a share; a shared person asks for a change ──
  if(name==='vendor_appraisal_share'){ const s=APS().find(x=>x.id===a.p_snapshot); if(!s||isAgentMe()||!apVendorOk(s)) return bad('Not found'); if(apNewest(s.chain_id)!==s) return bad('There\'s a newer version of this appraisal. Open that one to share it'); return nsMake(s,em,a,false); }
  if(name==='vendor_appraisal_shares'){ const s=APS().find(x=>x.id===a.p_snapshot); if(!s||!apVendorOk(s)) return bad('Not found');
    const nm=e=>{ for(const x of APS().filter(x=>x.chain_id===s.chain_id)){ const r=(x.recipients||[]).find(r=>String(r.email).toLowerCase()===e); if(r&&r.name) return r.name; } return 'another owner'; };
    const g=(DB.agreements||[]).filter(x=>x.property_id===s.property_id&&['sent','parked'].includes(x.status)&&DB.agreement_people.some(p=>p.agreement_id===x.id&&(p.user_id===me.id||String(p.email||'').toLowerCase()===em))).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?1:-1)[0];
    return ok({people:NSH().filter(n=>n.subject_id===s.chain_id).sort((x,y)=>x.created_at<y.created_at?1:-1).map(n=>({id:n.id,name:n.person_name,as:n.person_as,firm:n.person_firm,by:n.shared_by_email===em?'you':n.shared_by_name,at:n.created_at,...(o=>({until:o?o.until:nsUntil(n),version:o?o.version:null,current:!!o&&o.version===apNewest(s.chain_id).version}))(nsLive(n)?nsOpens(n,apNewest(s.chain_id).version):null),
      state:n.stopped_at?'stopped':nsLive(n)&&n.copies.some(id=>apOwnerOk(APS().find(x=>x.id===id),n.shared_by_email))?'live':'ended',stopped_at:n.stopped_at,stopped_by:!n.stopped_by?null:n.stopped_by===em?'you':AGENTS.includes(n.stopped_by)?'Tim':nm(n.stopped_by),
      opened_at:APE().filter(e=>e.kind==='opened'&&e.chain_id===s.chain_id&&e.actor===n.person_email&&(e.detail||{}).share_id&&(!n.stopped_at||e.at<=n.stopped_at)).map(e=>e.at).sort().pop()||null})),agreement_id:g?g.id:null}); }
  if(name==='appraisal_share_stop'){ const n=NSH().find(x=>x.id===a.p_share); if(!n||!(isAgentMe()||APS().some(x=>x.chain_id===n.subject_id&&apVendorOk(x)))) return bad('Not found'); if(n.stopped_at) return ok({stopped:true,already:true});
    NSH().filter(x=>x===n||(x.subject_id===n.subject_id&&x.person_email===n.person_email&&nsLive(x))).forEach(x=>{ x.stopped_at=now(); x.stopped_by=em; }); const s=APS().find(x=>x.id===n.copies[n.copies.length-1]); apEvent(s,'share_stopped',em,{version:s.version,share_id:n.id,name:n.person_name,as:n.person_as},true); save(); return ok({stopped:true,already:false}); }
  if(name==='vendor_appraisal_change_ask'){ const s=APS().find(x=>x.id===a.p_snapshot), n=s&&apShareOf(s), t=String(a.p_text||'').trim(); if(!n) return bad('Not found'); if(!t) return bad('Type what you\'d like changed first'); if(t.length>1500) return bad('Keep it under 1,500 characters'); if(/(https?:\/\/|www\.)/i.test(t)) return bad('Leave web links out. You can reply to the email with them');
    const was=APE().filter(e=>e.chain_id===s.chain_id&&e.kind==='change_asked'&&e.actor===em); if(was.length>=10||was.filter(e=>Date.parse(e.at)>Date.now()-864e5).length>=3) return bad('Tim has your earlier messages. Reply to the email to add to them');
    const ev=apEvent(s,'change_asked',em,nsWho(n,{version:s.version,text:t})), id=nsMail('change',s,{share_id:n.id,to_email:n.shared_by_email,to_name:n.shared_by_name,body:t}); save(); return ok({event_id:ev,mail_ids:[id],at:now()}); }
  if(name==='share_mail_mine') return ok(ASM().some(m=>m.id===a.p_id&&(isAgentMe()||(m.status==='queued'&&m.made_by===em))));
  if(name==='appraisal_vendor_can_read'){ const s=APS().find(x=>x.id===a.p_snapshot); return ok(!!s&&['appraisal-media','appraisal-video','property-files'].includes(a.p_bucket)&&!String(a.p_path||'').includes('..')&&apReaderOk(s)&&s.paths.some(p=>p.bucket===a.p_bucket&&p.path===a.p_path)); }
  // ── 050 Your priorities (the same rules as the database's functions): the set from the sent appraisal's own set-up (QA.priSet, a question
  // holding a link, phone number or email left out), answers in the question bank for the person and property, the person's row with the
  // set they saw; Tim's corners, suggestions shown and Needs you done. localStorage mockPriCalls: every call. ──
  const Q=window.QA;
  const priFor=aid=>{ const v=(DB.appraisal_views||[]).find(x=>x.id===aid)||{}, st=Q.priSet((v.setup||{}).priorities);
    return Q.priSet({title:apContact(st.title)?'':st.title,feePreamble:apContact(st.feePreamble)?'':st.feePreamble,thanks:apContact(st.thanks)?'':st.thanks,qs:st.qs.filter(q=>![q.text,q.help,q.tick].concat(q.choices).some(apContact))}); };
  const priAns=(q,v)=>{ if(!q||!v||typeof v!=='object') return null; if(typeof v.text==='string'&&v.text.trim().length>2000) throw new Error('Keep each answer under 2,000 characters'); if(typeof v.comment==='string'&&v.comment.trim().length>500) throw new Error('Keep the comment under 500 characters'); const a=Q.answerOf(q,v); return a; };
  const priRow=(s,st)=>{ let r=PRI().find(x=>x.chain_id===s.chain_id&&x.email===em); const pp=PP().find(x=>x.property_id===s.property_id&&x.email&&x.email.toLowerCase()===em), pl=pp&&PLK().find(l=>l.source==='property_people'&&l.source_id===pp.id);
    if(!r){ r={id:uid(),chain_id:s.chain_id,property_id:s.property_id,snapshot_id:s.id,email:em,contact_id:pl?pl.contact_id:null,qset:st,started_at:now(),updated_at:now(),finished_at:null,seen_at:null,seen_by:null,corners:{},suggestions:{},suggested_at:null,suggest_model:null}; PRI().push(r); }
    else Object.assign(r,{snapshot_id:s.id,qset:st,updated_at:now(),started_at:r.started_at||now(),contact_id:r.contact_id||(pl?pl.contact_id:null)}); return r; };
  // 098 ap_pri_shared: the shared sets on this appraisal this person is in, while still an owner; and what they answered there, newest first
  const priShared=ch=>PRI().filter(r=>r.chain_id===ch&&r.together&&(r.members||[]).includes(em)&&PP().some(x=>x.property_id===r.property_id&&(x.role||'owner')==='owner'&&String(x.email||'').trim().toLowerCase()===em)).map(r=>r.id);
  const priOf=(ids,k)=>QA().filter(x=>x.source==='appraisal_priorities'&&ids.includes(x.source_ref)&&(!k||x.question_key===k)).sort((x,y)=>x.answered_at<y.answered_at?1:-1);
  const priBare=v=>{ const o=Object.assign({},v||{}); ['confirmed','from_suggestion','with_tim','q','type'].forEach(k=>delete o[k]); return apCanon(o); };
  if(['vendor_priorities_read','vendor_priorities_save','vendor_priorities_finish'].includes(name)){ try{ const l=JSON.parse(localStorage.getItem('mockPriCalls')||'[]'); l.push({name,a}); localStorage.setItem('mockPriCalls',JSON.stringify(l)); }catch(_){}
    const s=APS().find(x=>x.id===a.p_snapshot); if(!s||!em||!apVendorOk(s)) return bad('Not found'); const st=priFor(s.appraisal_id), r0=PRI().find(x=>x.chain_id===s.chain_id&&x.email===em);
    if(name==='vendor_priorities_read'){ const ans={}; if(r0) QA().filter(x=>x.source==='appraisal_priorities'&&x.source_ref===r0.id).forEach(x=>{ ans[x.question_key]=c(x.value); });
      const sh={}, own=k=>r0&&priOf([r0.id],k)[0]; priOf(priShared(s.chain_id)).forEach(x=>{ const o=own(x.question_key); if(!sh[x.question_key]&&!(o&&o.answered_at>=x.answered_at)) sh[x.question_key]=c(x.value); });
      const sug={}; if(r0) Object.entries(r0.suggestions||{}).forEach(([k,v])=>{ if(v&&v.shown===true&&v.answer&&!ans[k]&&!sh[k]) sug[k]=c(v.answer); });
      const tc=TLT().find(t=>t.property_id===s.property_id&&!t.closed_at&&t.campaign_shared_at);
      return ok({places:Q.placesOf(st),shared:sh,campaign:tc&&tlParty(s.property_id)?s.property_id:null,set:Object.assign({},st,{qs:st.qs.map(q=>{ const o=Object.assign({},q); delete o.counts; return o; })}),answers:ans,suggestions:sug,finished:!!(r0&&r0.finished_at)}); }
    if(name==='vendor_priorities_save'){ const q=st.qs.find(x=>x.key===a.p_key&&!x.off); if(!q) return bad('That question isn\'t on this appraisal'); let v; try{ v=priAns(q,a.p_value); }catch(e){ return bad(e.message); } if(!v) return bad('Add an answer first');
      // "confirmed" or "changed from a suggestion" only where Tim ticked a suggestion for this question for this person
      if((v.confirmed||v.from_suggestion)&&!(r0&&r0.suggestions&&r0.suggestions[a.p_key]&&r0.suggestions[a.p_key].shown===true)) return bad('There\'s no suggestion to confirm for this question');
      const r=priRow(s,st); if(!(DB.qa_questions||=[]).some(x=>x.key===a.p_key)) DB.qa_questions.push({key:a.p_key,text:q.text.slice(0,300),kind:q.type==='choice'?'choice':'text',grp:'priorities',position:700,vendor_visible:true,active:true});
      const ex=QA().find(x=>x.question_key===a.p_key&&x.source==='appraisal_priorities'&&x.source_ref===r.id), sh=priOf(priShared(s.chain_id),a.p_key)[0], mine=!!ex&&(!sh||ex.answered_at>=sh.answered_at), prev=mine?ex:sh;
      { const o=mine&&Object.assign({},ex.value); if(o){ delete o.with_tim; if(apCanon(o)===apCanon(v)){ save(); return ok({saved:true,at:ex.answered_at}); } } }
      // 098: a note for Tim when it changes an answer he already had; never a first answer, or one still being written (ten minutes)
      const chg=APE().filter(e=>e.actor===em&&e.kind==='answer_changed'&&(e.detail||{}).key===a.p_key);
      if(prev&&priBare(prev.value)!==priBare(v)&&!(mine&&!ex.value.with_tim&&Date.parse(ex.first_at||0)>Date.now()-600e3&&!chg.some(e=>e.chain_id===s.chain_id))&&!chg.some(e=>e.snapshot_id===s.id&&!e.notified_at&&!e.seen_at))
        APE().push({id:APE().length+1,snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,kind:'answer_changed',actor:em,at:now(),detail:{version:s.version,key:a.p_key,question:q.text.slice(0,300)},notified_at:null,seen_at:null});
      if(ex) Object.assign(ex,{value:v,answered_at:now(),recorded_by:em}); else QA().push({id:uid(),question_key:a.p_key,property_id:s.property_id,contact_id:r.contact_id,value:v,source:'appraisal_priorities',source_ref:r.id,by_vendor:true,answered_at:now(),first_at:now(),recorded_by:em});
      save(); return ok({saved:true,at:now()}); }
    const r=priRow(s,st); r.finished_at=r.finished_at||now(); save(); return ok({finished:true}); }
  // ── 053: answered with Tim in person (presenting mode): Tim only; the owners on the property file with an email, or 'together' (one shared
  // set linked to every owner then on file); each answer marked with_tim, recorded by Tim; finishing marks it seen (Tim was there) ──
  if(['agent_priorities_people','agent_priorities_together_read','agent_priorities_in_person_save','agent_priorities_in_person_finish'].includes(name)){
    try{ const l=JSON.parse(localStorage.getItem('mockPriCalls')||'[]'); l.push({name,a}); localStorage.setItem('mockPriCalls',JSON.stringify(l)); }catch(_){}
    if(!isAgentMe()) return bad('Agent only'); const v=(DB.appraisal_views||[]).find(x=>x.id===a.p_appraisal); if(!v||!v.property_id) return bad('Not found');
    const chain=apChain(v.id), owners=[]; PP().filter(x=>x.property_id===v.property_id&&(x.role||'owner')==='owner'&&/.@./.test(String(x.email||''))).sort((x,y)=>(x.position||0)-(y.position||0)).forEach(x=>{ const em2=String(x.email).trim().toLowerCase(); if(owners.some(o=>o.email===em2)) return;
      const pl=PLK().find(l=>l.source==='property_people'&&l.source_id===x.id); owners.push({email:em2,name:String(x.pref_name||'').trim()||String(x.legal_name||'').trim()||em2,contact_id:x.contact_id||(pl?pl.contact_id:null)}); });
    // a shared set belongs to exactly the owners on file when it was made: a different group gets a new one, never merged (053)
    const gkey='together:'+owners.map(o=>o.email).sort().join(',');
    if(name==='agent_priorities_people') return ok({people:owners.map(o=>({email:o.email,name:o.name,started:PRI().some(r=>r.chain_id===chain&&r.email===o.email&&r.started_at)})),together_started:PRI().some(r=>r.chain_id===chain&&r.email===gkey&&r.started_at)});
    let w=String(a.p_who||'').trim().toLowerCase(); if(!(w==='together'||owners.some(o=>o.email===w))) return bad('Choose who is answering');
    if(w==='together'){ if(!owners.length) return bad('No owner on the property file has an email yet'); w=gkey; }
    const st=priFor(v.id), r0=PRI().find(x=>x.chain_id===chain&&x.email===w);
    if(name==='agent_priorities_together_read'){ const ans={}; if(r0) QA().filter(x=>x.source==='appraisal_priorities'&&x.source_ref===r0.id).forEach(x=>{ ans[x.question_key]=c(x.value); });
      return ok({set:Object.assign({},st,{qs:st.qs.map(q=>{ const o=Object.assign({},q); delete o.counts; return o; })}),answers:ans,finished:!!(r0&&r0.finished_at)}); }
    const row=()=>{ let r=r0; const tg=w.startsWith('together:'), mem=tg?owners.map(o=>o.email).sort():[], cid=tg?null:(owners.find(o=>o.email===w)||{}).contact_id||null, sn=APS().find(x=>x.appraisal_id===v.id);
      if(!r){ r={id:uid(),chain_id:chain,property_id:v.property_id,snapshot_id:sn?sn.id:null,email:w,contact_id:cid,qset:st,started_at:now(),updated_at:now(),finished_at:null,seen_at:null,seen_by:null,corners:{},suggestions:{},suggested_at:null,suggest_model:null,together:tg,members:mem,with_tim_at:now(),with_tim_by:me.email}; PRI().push(r); }
      else Object.assign(r,{qset:st,contact_id:r.contact_id||cid,started_at:r.started_at||now(),updated_at:now(),with_tim_at:now(),with_tim_by:me.email}); return r; };
    if(name==='agent_priorities_in_person_save'){ const q=st.qs.find(x=>x.key===a.p_key&&!x.off); if(!q) return bad('That question isn\'t on this appraisal');
      const pv=Object.assign({},a.p_value||{}); delete pv.confirmed; delete pv.from_suggestion; let v2; try{ v2=priAns(q,pv); }catch(e){ return bad(e.message); } if(!v2) return bad('Add an answer first');
      v2=Object.assign({},v2,{with_tim:true}); const r=row(); if(!(DB.qa_questions||=[]).some(x=>x.key===a.p_key)) DB.qa_questions.push({key:a.p_key,text:q.text.slice(0,300),kind:q.type==='choice'?'choice':'text',grp:'priorities',position:700,vendor_visible:true,active:true});
      const ex=QA().find(x=>x.question_key===a.p_key&&x.source==='appraisal_priorities'&&x.source_ref===r.id);
      if(ex) Object.assign(ex,{value:v2,answered_at:now(),recorded_by:me.email}); else QA().push({id:uid(),question_key:a.p_key,property_id:v.property_id,contact_id:r.contact_id,value:v2,source:'appraisal_priorities',source_ref:r.id,by_vendor:true,answered_at:now(),first_at:now(),recorded_by:me.email});
      save(); return ok({saved:true,at:now()}); }
    const r=row(); r.finished_at=r.finished_at||now(); r.seen_at=r.seen_at||now(); r.seen_by=r.seen_by||me.email; save(); return ok({finished:true}); }
  if(['agent_priorities_corner','agent_priorities_show','agent_priorities_seen'].includes(name)){ if(!isAgentMe()) return bad('Agent only'); const r=PRI().find(x=>x.id===a.p_id); if(!r) return bad('Not found');
    if(name==='agent_priorities_corner'){ if(!['time','motivation','price'].includes(a.p_corner)) return bad('Choose Time, Motivation or Price'); r.corners=Object.assign({},r.corners,{[a.p_corner]:{on:!!a.p_on,at:now(),by:me.email}}); save(); return ok(c(r.corners)); }
    if(name==='agent_priorities_show'){ if(!(r.suggestions||{})[a.p_key]) return bad('Not found'); r.suggestions[a.p_key].shown=!!a.p_on; save(); return ok(c(r.suggestions[a.p_key])); }
    r.seen_at=r.seen_at||now(); r.seen_by=r.seen_by||me.email; save(); return ok(true); }
  // ── 051: Tim's standard documents (the database's rules: Tim only; a version's file in its own folder with its number, a PDF in storage
  // of the size stated; never deleted) ──
  if(['agent_std_doc_add','agent_std_doc_version','agent_std_doc_rename','agent_std_doc_archive'].includes(name)){ if(!isAgentMe()) return bad('Agent only');
    const SD=()=>(DB.std_documents||=[]), SV=()=>(DB.std_document_versions||=[]), tt=x=>String(x==null?'':x).replace(/\s+/g,' ').trim();
    const tProb=t=>!t||t.length>120?'Give it a title (up to 120 characters)':apprWording(t)||(apContact(t)?'A title can\'t hold a link, a phone number or an email':'');
    const fProb=(id,v,f)=>{ if(!f||typeof f!=='object') return 'Choose a PDF'; if(!new RegExp('^library/'+id+'/v'+v+'-[A-Za-z0-9._-]{1,120}\\.pdf$').test(String(f.path||''))) return 'That file isn\'t where this document\'s files go';
      if(!/^[0-9a-f]{64}$/.test(String(f.sha256||''))) return 'The file\'s fingerprint is missing'; const o=SO()[f.path]; if(!o) return 'The file hasn\'t arrived yet. Try again in a moment';
      if(o.mime!=='application/pdf') return 'Only a PDF can be a standard document'; if(+o.size!==+f.size) return 'The file isn\'t the size it should be. Upload it again'; return ''; };
    const d=SD().find(x=>x.id===a.p_id);
    if(name==='agent_std_doc_add'){ if(!a.p_id||d) return bad('That document is already filed'); const t=tt(a.p_title), tp=tProb(t); if(tp) return bad(tp); const fp=fProb(a.p_id,1,a.p_file); if(fp) return bad(fp);
      const n={id:a.p_id,title:t,created_at:now(),created_by:me.email,updated_at:now(),archived_at:null}; SD().push(n); SV().push({id:uid(),doc_id:a.p_id,version:1,path:a.p_file.path,file_name:String(a.p_file.name||'document.pdf').slice(0,200),size_bytes:+a.p_file.size,sha256:a.p_file.sha256,created_at:now(),created_by:me.email}); save(); return ok(c(n)); }
    if(!d) return bad('Not found');
    if(name==='agent_std_doc_version'){ if(d.archived_at) return bad('Bring it back before replacing it'); const v=SV().filter(x=>x.doc_id===d.id).reduce((m,x)=>Math.max(m,x.version),0)+1; const fp=fProb(d.id,v,a.p_file); if(fp) return bad(fp);
      SV().push({id:uid(),doc_id:d.id,version:v,path:a.p_file.path,file_name:String(a.p_file.name||'document.pdf').slice(0,200),size_bytes:+a.p_file.size,sha256:a.p_file.sha256,created_at:now(),created_by:me.email}); d.updated_at=now(); save(); return ok({id:d.id,version:v}); }
    if(name==='agent_std_doc_rename'){ const t=tt(a.p_title), tp=tProb(t); if(tp) return bad(tp); d.title=t; d.updated_at=now(); save(); return ok(c(d)); }
    d.archived_at=a.p_archive===false?null:(d.archived_at||now()); d.updated_at=now(); save(); return ok(c(d)); }
  // 049 vendor_appraisal_doc_open: one open by a person who may read that copy, of an item in it; Tim's own never; 60 an hour at most
  if(name==='vendor_appraisal_doc_open'){ const s=APS().find(x=>x.id===a.p_snapshot); if(!s||!em||!apReaderOk(s)) return bad('Not found'); if(isAgentMe()) return ok({logged:false});
    const it=[].concat(...(s.content.sections||[]).filter(x=>x.type==='docs').map(x=>x.items||[])).find(i=>i.id===a.p_item); if(!it) return bad('Not found');
    const L=(DB.appraisal_doc_opens||=[]); if(L.filter(o=>o.snapshot_id===s.id&&o.actor===em&&Date.now()-new Date(o.at).getTime()<3600e3).length>=60) return ok({logged:false});
    L.push({id:L.length+1,snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,item:a.p_item,title:String(it.title).slice(0,200),actor:em,at:now()}); save(); return ok({logged:true}); }
  if(name==='vendor_appraisal_ask_update'){ const s=APS().find(x=>x.id===a.p_snapshot); const own=s&&apOwnerOk(s,em), sh=s&&!own?apShareOf(s,true):null, cl=s&&apWithdrawn(s); if(!s||!(own||sh)) return bad('Not found'); if(!cl&&Date.now()<apEnds(s).getTime()) return bad('This appraisal is still current');
    const nw=newestFor(s.chain_id); if(nw&&nw.version>s.version&&Date.now()<apEnds(nw).getTime()) return bad('There\'s a newer version of this appraisal, which is still current');
    let ev=null; if(!APE().some(e=>e.snapshot_id===s.id&&e.kind==='update_asked'&&e.actor===em)){ ev=APE().length+1; APE().push({id:ev,snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,kind:'update_asked',actor:em,at:now(),detail:Object.assign({version:s.version},sh?nsWho(sh):{},cl?{withdrawn:true}:{}),notified_at:null,seen_at:null}); }
    save(); return ok({event_id:ev,asked:true}); }
  if(name==='appraisal_event_mine'){ const e=APE().find(x=>x.id===a.p_event); return ok(!!e&&!['sent','answer_changed'].includes(e.kind)&&!e.notified_at&&e.actor===em); }
  const s=APS().find(x=>x.id===a.p_snapshot); if(!s||apNewest(s.chain_id)!==s) return bad('Not found');
  if(name==='vendor_appraisal_proceed'){ const p=PT().find(x=>x.id===s.property_id)||{};
    let pl=(DB.prelistings||[]).filter(l=>l.property_id===s.property_id&&l.status!=='closed'&&(!p.cycle_at||l.created_at>=p.cycle_at)&&String(l.contact_email||'').toLowerCase()===em).sort((x,y)=>x.created_at<y.created_at?1:-1)[0];
    if(!pl){ const pp=PP().find(x=>x.property_id===s.property_id&&['owner','contact'].includes(x.role||'owner')&&String(x.email||'').toLowerCase()===em), rg=((s.content.fields||{}).ranges||[])[0], pr=((s.content.sections||[]).find(x=>x.type==='plans')||{items:[]}).items.find(x=>x.rec);
      const fm=n=>Number(n).toLocaleString('en-NZ'); const ap={}; if(rg&&typeof rg.low==='number'&&typeof rg.high==='number') ap.price='$'+fm(rg.low)+' to $'+fm(rg.high); if(((s.content.fields||{}).method||{}).name) ap.method=s.content.fields.method.name; if(pr) ap.marketing=pr.name; ap.from_appraisal=s.chain_id;
      pl={id:uid(),address:p.address||s.content.address,contact_name:pp?pp.legal_name:null,contact_email:em,property_id:s.property_id,appraisal_id:s.appraisal_id,status:'appraisal',proceeded_at:now(),appraisal:ap,answers:{},plan:{},user_id:null,created_at:now(),updated_at:now()};
      (DB.prelistings||=[]).push(pl); mergePerson(s.property_id,pl.contact_name,'',em,'',null,'appraisal'); syncPrelisting(pl); }
    else if(!pl.appraisal_id) pl.appraisal_id=s.appraisal_id;
    let ev=null; if(!APE().some(e=>e.chain_id===s.chain_id&&e.kind==='proceeded'&&e.actor===em)){ ev=APE().length+1; APE().push({id:ev,snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,kind:'proceeded',actor:em,at:now(),detail:{prelisting_id:pl.id},notified_at:null,seen_at:null}); }
    save(); return ok({prelisting_id:pl.id,event_id:ev}); }
  if(name==='vendor_appraisal_plan_save'){ const P=a.p_plan; if(!P||typeof P!=='object'||!P.sel||typeof P.sel!=='object'||Array.isArray(P.sel)) return bad('That plan couldn\'t be read. Build it again');
    const clean={}; const ks=Object.keys(P.sel); if(ks.length>80) return bad('That plan couldn\'t be read. Build it again');
    for(const k of ks){ const v=P.sel[k]; if(!/^[a-z0-9_]{1,40}$/.test(k)||typeof v!=='number'||!Number.isInteger(v)||v<1||v>99) return bad('That plan couldn\'t be read. Build it again'); clean[k]=v; }
    if(!ks.length) return bad('Choose at least one item for your plan'); if(typeof P.total!=='number'||P.total<0||P.total>1e6) return bad('That plan couldn\'t be read. Build it again');
    const plan={sel:clean,total:Math.round(P.total*100)/100}; if(/^[a-z0-9_]{1,40}$/.test(P.band||'')) plan.band=P.band; if(typeof P.on_request==='number'&&P.on_request>=0&&P.on_request<=80) plan.on_request=Math.round(P.on_request);
    // one current plan per person per appraisal, at most 10 saves per person per version; Tim told once per person per copy
    const mine=APP().filter(p=>p.snapshot_id===s.id&&p.email===em); if(mine.length>=10) return bad('Your plan has been saved 10 times, which is as many as can be kept. '+(apTimReachM(sitePublic(siteRow()))||'Get in touch with Tim')+' to change it');
    mine.forEach(p=>{ if(!p.superseded_at) p.superseded_at=now(); });
    const row={id:uid(),snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,email:em,user_id:S.user.id,plan,created_at:stamp(),superseded_at:null}; APP().push(row);
    let ev=null; if(!APE().some(e=>e.snapshot_id===s.id&&e.kind==='plan_built'&&e.actor===em)){ ev=APE().length+1; APE().push({id:ev,snapshot_id:s.id,chain_id:s.chain_id,property_id:s.property_id,kind:'plan_built',actor:em,at:now(),detail:{plan_id:row.id,total:plan.total},notified_at:null,seen_at:null}); }
    save(); return ok({plan_id:row.id,event_id:ev}); }
  }catch(e){ return bad(e.message); }
  return bad('unknown rpc '+name); }
// the notify function's appraisal emails (mirrors fn/appraisal_notify_handler.ts): nothing is sent; each would-be email is in
// localStorage apMail. mockApMailFail = '1': the mail server refuses.
function apNotifyInvoke(b){ const me=S&&S.user, res=(d,st)=>st&&st>=400?Promise.resolve({data:null,error:{message:String(st),context:{json:async()=>d}}}):ok(d);
  const log=x=>{ const l=JSON.parse(localStorage.getItem('apMail')||'[]'); l.push(x); localStorage.setItem('apMail',JSON.stringify(l)); };
  if(offline()) return Promise.resolve({data:null,error:{message:'Failed to fetch'}});
  if(b.type==='ap_send'){ if(!isAgentMe()) return res({error:'Not allowed'},403); const m=APM().find(x=>x.id===b.mail_id&&['queued','failed'].includes(x.status)); if(!m) return res({ok:false,error:'This email is already being sent, or has gone.'},409);
    const s=APS().find(x=>x.id===m.snapshot_id); m.status='sending';
    if(localStorage.getItem('mockApMailFail')==='1'){ m.status='failed'; m.error='smtp down'; save(); return ok({ok:false,error:'It didn\'t send: smtp down. Nothing went. Try again.'}); }
    const link='https://packages.dunnerstunner.co.nz/onboarding/?appraisal='+s.chain_id; log({kind:'appraisal_sent',to:m.to_addr,subject:m.subject,link,html:window.MAIL.toHtml(m.body,link,{token:window.MAIL.APPRAISAL_LINK,label:'Open my appraisal'})});
    m.status='sent'; m.sent_at=now(); m.error=null; save(); return ok({ok:true}); }
  if(b.type==='ap_event'){ const e=APE().find(x=>x.id===b.event_id); if(!me||!e||e.kind==='sent'||e.notified_at||e.actor!==apEmail()) return res({error:'Not allowed'},403);
    e.notified_at=now(); const s=APS().find(x=>x.id===e.snapshot_id); const n=window.MAIL.appraisalEventNotice({kind:e.kind,who:((s.recipients||[]).find(r=>r.email===e.actor)||{}).name||(e.detail||{}).name||e.actor,address:s.content.address,version:s.version,total:(e.detail||{}).total,visit:(e.detail||{}).visit,detail:e.detail||{}});
    log({kind:'appraisal_'+e.kind,to:'tim',subject:n.subject}); save(); return ok({ok:true}); }
  // 092: the sharing emails, one person each (share_mail_mine, share_mail_take, share_mail_done); the reasons for a failure only to Tim
  if(b.type==='ap_share_mail'){ const ids=[...new Set(b.ids||[])]; if(!me||!ids.length||ids.length>30||ids.some(x=>!UUIDX.test(x))) return res({error:'Bad request'},400); const ag=isAgentMe(), em=apEmail(); let sent=0, refused=0; const failed=[];
    ids.forEach(id=>{ const m=ASM().find(x=>x.id===id); if(!m||!(ag||(m.status==='queued'&&m.made_by===em))){ refused++; return; } if(!['queued','failed'].includes(m.status)) return;
      const s=APS().find(x=>x.id===m.snapshot_id), n=(m.kind==='updated'&&apShareOf(s,false,m.to_email))||NSH().find(x=>x.id===m.share_id)||{}, w=APW().find(x=>x.id===m.withdrawal_id)||{}; const fail=t=>{ m.status='failed'; m.error=t; failed.push({id,error:t}); };
      if(['share','updated'].includes(m.kind)&&!apShareOf(s,false,m.to_email)) return fail('Their access had stopped, so nothing was sent'); if(['share_note','change'].includes(m.kind)&&!apOwnerOk(s,m.to_email)) return fail('They can\'t open this appraisal any more, so nothing was sent');
      if(localStorage.getItem('mockShareMailFail')==='1') return fail('smtp down');
      const t=window.MAIL.appraisalShareMail({kind:m.kind,name:m.to_name,address:s.content.address,version:s.version,by:m.by_name||n.shared_by_name,by_tim:n.id?AGENTS.includes(m.made_by):null,person:n.person_name,as:n.person_as,note:m.kind==='share'?m.body:'',until:n.id?nsUntil(n):null,changed:s.content.whats_changed,text:m.body,message:w.message});
      log({kind:'appraisal_'+m.kind,to:m.to_email,subject:t.subject,body:t.body,label:t.label}); m.status='sent'; m.sent_at=now(); m.error=null; sent++; });
    save(); if(refused===ids.length) return res({error:'Not allowed'},403); return ok(failed.length?{ok:false,sent,failed:ag?failed:failed.map(f=>({id:f.id}))}:{ok:true,sent}); }
  // 051: one email to Tim per batch of a vendor's document opens (appraisal_doc_opens_claim: every open of that person's copy not yet
  // emailed, once the first is ten minutes old); never to the vendor; the sweep is Tim's (his Home)
  const claim=(sid,em)=>{ const s=APS().find(x=>x.id===sid); if(!s) return null; const M=(DB.appraisal_doc_mail||=[]), done=new Set([].concat(...M.filter(x=>x.snapshot_id===sid&&x.actor===em).map(x=>x.open_ids)));
    const L=(DB.appraisal_doc_opens||[]).filter(o=>o.snapshot_id===sid&&o.actor===em&&!done.has(o.id)).sort((x,y)=>x.at<y.at?-1:1); if(!L.length||Date.now()-new Date(L[0].at).getTime()<600e3) return null;
    M.push({id:M.length+1,snapshot_id:sid,actor:em,open_ids:L.map(o=>o.id),claimed_at:now()});
    return {opens:L.map(o=>({item:o.item,title:o.title,at:o.at})),address:s.content.address,appraisal_id:s.appraisal_id,version:s.version,who:((s.recipients||[]).find(r=>r.email===em)||{}).name||(NSH().find(n=>n.person_email===em&&n.copies.includes(s.id))||{}).person_name||null,email:em}; };
  const mailBatch=bt=>{ const n=window.MAIL.appraisalDocNotice({who:bt.who||bt.email,address:bt.address,docs:bt.opens,portalUrl:'https://portal.dunnerstunner.co.nz/appraisals/'+bt.appraisal_id}); log({kind:'appraisal_doc_open',to:'tim',subject:n.subject,body:n.body}); };
  if(b.type==='ap_doc_open'){ const s=APS().find(x=>x.id===b.snapshot_id); if(!me||!s||!apReaderOk(s)||isAgentMe()) return res({error:'Not allowed'},403);
    const bt=claim(s.id,apEmail()); if(!bt){ save(); return ok({ok:true,note:'nothing due yet'}); } mailBatch(bt); save(); return ok({ok:true,sent:bt.opens.length}); }
  if(b.type==='ap_doc_sweep'){ if(!isAgentMe()) return res({error:'Not allowed'},403); const M=(DB.appraisal_doc_mail||=[]); let n=0;
    const pairs=[...new Set((DB.appraisal_doc_opens||[]).map(o=>o.snapshot_id+'|'+o.actor))].map(k=>k.split('|'));
    pairs.forEach(([sid,em])=>{ const bt=claim(sid,em); if(bt){ mailBatch(bt); n++; } });
    // 098: a seller's changed answers, in the same call: taken once, ten minutes after the first (appraisal_changes_claim)
    [...new Set((DB.appraisal_events||[]).filter(e=>e.kind==='answer_changed'&&!e.notified_at).map(e=>e.snapshot_id+'|'+e.actor))].map(k=>k.split('|')).forEach(([sid,em])=>{ const s=APS().find(x=>x.id===sid);
      const E=(DB.appraisal_events||[]).filter(e=>e.kind==='answer_changed'&&!e.notified_at&&e.snapshot_id===sid&&e.actor===em).sort((x,y)=>x.at<y.at?-1:1); if(!s||!E.length||Date.now()-new Date(E[0].at).getTime()<600e3) return;
      E.forEach(e=>{ e.notified_at=now(); }); const nt=window.MAIL.appraisalChangesNotice({who:((s.recipients||[]).find(r=>r.email===em)||{}).name||em,address:s.content.address,questions:[...new Set(E.map(e=>e.detail.question))],portalUrl:'https://portal.dunnerstunner.co.nz/appraisals/'+s.appraisal_id});
      log({kind:'appraisal_answer_changed',to:'tim',subject:nt.subject,body:nt.body}); n++; }); save(); return ok({ok:true,sent:n}); }
  return res({error:'Unknown type'},400); }
// ── 085: Buyer development (mirrors migrations/085_buyer_development.sql) ──
// buyer_plans and buyer_profiles: Tim reads them; nobody writes them directly; a vendor reads none. The three agent_buyers_* functions,
// with the version check (a stale save changes nothing and says so), the same save twice counting once, "agreed" holding the very line
// that was agreed, five buyers besides the mirror, and the seller's words as one answer in the question bank (wd_in_mind).
const BD_TABLES=['buyer_plans','buyer_profiles'], BD_RPCS=['agent_buyers_get','agent_buyers_save','agent_buyers_words'];
const BDP=()=>(DB.buyer_plans||=[]), BDB=()=>(DB.buyer_profiles||=[]);
function bdWordsRow(pid,per){ const FVX=(DB.first_visits||[]).filter(f=>f.property_id===pid).map(f=>f.id), PX=(DB.first_visit_people||[]).filter(x=>FVX.includes(x.first_visit_id));
  return (DB.qa_answers||[]).filter(a=>a.question_key==='wd_in_mind'&&a.property_id===pid&&!a.by_vendor&&(per?a.source_ref===per||PX.some(x=>x.id===a.source_ref&&x.property_person_id===per):a.source_ref===pid||FVX.includes(a.source_ref)))
    .sort((x,y)=>x.answered_at<y.answered_at?1:x.answered_at>y.answered_at?-1:0)[0]||null; }
function bdJson(pid){ const p=BDP().find(x=>x.property_id===pid), plan=p?Object.assign({},p):null; if(plan){ delete plan.last_save; delete plan.property_id; }
  return {property_id:pid,plan,version:p?p.version:0,buyers:BDB().filter(b=>b.property_id===pid&&!b.removed_at).sort((a,b)=>(b.kind==='mirror')-(a.kind==='mirror')||a.position-b.position||(a.created_at<b.created_at?-1:1))
    .map(b=>({id:b.id,kind:b.kind,name:b.name,who:b.who,why:b.why,uses:b.uses,chosen:b.chosen,position:b.position,premium:b.premium==null?null:b.premium,premium_why:b.premium_why,note:b.note}))}; }
function bdRpc(name,a){ if(offline()) return bad('Failed to fetch'); if(!isAgentMe()) return bad('Agent only');
  const pid=a.p_property, prop=(DB.properties||[]).find(x=>x.id===pid), me=S.user.email; if(!prop) return bad('Property not found');
  const T=(v,n,w)=>{ if(v==null) return ''; if(typeof v!=='string') throw new Error(w+' has to be words'); const t=v.trim(); if(t.length>n) throw new Error(w+' is too long (up to '+n+' letters)'); return t; };
  const L=(v,c,n,w)=>{ if(v==null) return []; if(!Array.isArray(v)) throw new Error(w+' has to be a list'); const o=v.map(x=>T(x,n,'A line in '+w)).filter(Boolean); if(o.length>c) throw new Error(w+' holds up to '+c+' lines'); return o; };
  const U=v=>{ if(v==null) return []; if(!Array.isArray(v)) throw new Error('The spaces have to be a list'); const o=v.map(x=>({space:T(x.space,60,'The space'),use:T(x.use,400,'How a space would be used')})).filter(x=>x.space&&x.use); if(o.length>40) throw new Error('Up to 40 spaces for each buyer'); return o; };
  const one=s=>s.replace(/\s+/g,' ').trim();
  try{
  if(name==='agent_buyers_get'){ const PPL=PP().filter(x=>x.property_id===pid&&x.role!=='former').sort((x,y)=>(x.position||0)-(y.position||0)), QQ=DB.qa_questions||[], FVX=(DB.first_visits||[]).filter(f=>f.property_id===pid).sort((x,y)=>x.started_at<y.started_at?1:-1);
    const grp=k=>/^story_/.test(k)?'story':/^ib_/.test(k)||k==='ideal_for'?'ideal_buyers':(QQ.find(q=>q.key===k)||{}).grp, lab=k=>(QQ.find(q=>q.key===k)||{}).text||(window.PLISTS.STORY.concat(window.PLISTS.IDEAL_BUYER).find(x=>x[0]===k)||[k,k])[1];
    return ok(Object.assign(bdJson(pid),{address:prop.address,visit:FVX[0]?FVX[0].id:null,people:PPL.map(x=>({id:x.id,name:(x.pref_name||'').trim()||x.legal_name||''})).filter(x=>x.name),
      words:[null].concat(PPL.map(x=>x.id)).map(per=>({per,r:bdWordsRow(pid,per)})).filter(x=>x.r).map(x=>({person:x.per,text:x.r.value,at:x.r.answered_at})),
      answers:(DB.qa_answers||[]).filter(x=>x.property_id===pid&&x.source!=='appraisal_priorities'&&x.question_key!=='wd_in_mind'&&['story','ideal_buyers'].includes(grp(x.question_key))).map(x=>{ const vp=(DB.first_visit_people||[]).find(y=>y.id===x.source_ref), pp=vp&&PP().find(y=>y.id===vp.property_person_id);
        return {key:x.question_key,text:lab(x.question_key),grp:grp(x.question_key),value:x.value,at:x.answered_at,who:pp?(pp.pref_name||pp.legal_name):null}; }).sort((x,y)=>(x.grp==='story'?0:1)-(y.grp==='story'?0:1)),
      rooms:(DB.property_rooms||[]).filter(r=>r.property_id===pid&&!r.archived_at).sort((x,y)=>(x.position||0)-(y.position||0)).map(r=>({id:r.id,label:r.label}))})); }
  if(propRemoved(pid)) return bad('This property file is in Removed. Bring it back first');
  if(name==='agent_buyers_words'){ const t=String(a.p_value||'').trim(); if(t.length>4000) return bad('Up to 4000 letters'); const per=a.p_person||null; let cid=null;
    if(per){ const x=PP().find(y=>y.id===per&&y.property_id===pid&&y.role!=='former'); if(!x) return bad("That person isn't on this property file"); cid=x.contact_id||null; }
    let r=bdWordsRow(pid,per); if(a.p_was!=null){ const cur=String((r&&r.value)||'').trim(); if(cur!==String(a.p_was).trim()&&cur!==t) return ok({ok:false,stale:true,person:per,text:cur,at:r?r.answered_at:null}); }
    let src,ref; if(r){ src=r.source; ref=r.source_ref; } else { const fv=(DB.first_visits||[]).filter(f=>f.property_id===pid).sort((x,y)=>x.started_at<y.started_at?1:-1)[0];
      if(!per) ref=fv?fv.id:pid; else { const vp=fv&&(DB.first_visit_people||[]).find(x=>x.first_visit_id===fv.id&&x.property_person_id===per); ref=vp?vp.id:per; } src=ref===pid||ref===per?'tim':'first_visit'; }
    qaPut('wd_in_mind',pid,cid,t,src,ref,false,me); save(); r=bdWordsRow(pid,per); return ok({ok:true,person:per,text:r?r.value:'',at:r?r.answered_at:null}); }
  // agent_buyers_save: everything is worked out first, so a refused save changes nothing
  const d=a.p_plan||{}, list=a.p_buyers||[]; let p=BDP().find(x=>x.property_id===pid);
  if(p&&a.p_save&&p.last_save===a.p_save) return ok(Object.assign(bdJson(pid),{ok:true}));
  if((p?p.version:0)!==(a.p_version||0)) return ok(Object.assign(bdJson(pid),{ok:false,stale:true}));
  const fresh=!p, n=Object.assign({property_id:pid,summary:'',headline:'',ad_line:'',vision:'',agreed_at:null,agreed_by:null,shots:[],tips:[],targets:[],spaces:[],private_note:'',version:0,created_at:now()},p);
  Object.keys(d).forEach(k=>{ if(!['summary','headline','ad_line','vision','agreed','shots','tips','targets','spaces','private_note'].includes(k)) throw new Error('Unknown part of the plan: '+k); });
  if('summary' in d) n.summary=T(d.summary,1500,'The summary'); if('headline' in d) n.headline=T(d.headline,120,'The headline'); if('ad_line' in d) n.ad_line=T(d.ad_line,400,'The sample ad line'); if('private_note' in d) n.private_note=T(d.private_note,4000,'Your private note');
  if('shots' in d) n.shots=L(d.shots,20,300,'the photo shot list'); if('tips' in d) n.tips=L(d.tips,20,300,'the presentation tips'); if('targets' in d) n.targets=L(d.targets,20,300,'who to target'); if('spaces' in d) n.spaces=L(d.spaces,20,60,'the spaces you added');
  if('vision' in d){ const v=one(T(d.vision,300,'The shared vision')); if(v!==n.vision){ n.agreed_at=null; n.agreed_by=null; } n.vision=v; }
  if('agreed' in d){ const g=one(T(d.agreed,300,'The line you agreed')); if(g&&g===n.vision){ if(!n.agreed_at){ n.agreed_at=now(); n.agreed_by=me; } } else { n.agreed_at=null; n.agreed_by=null; } }
  const rows=BDB().map(b=>Object.assign({},b));
  for(const x of list){ if(!UUIDX.test(String(x.id||''))) throw new Error('Each buyer needs their own id'); let b=rows.find(y=>y.id===x.id); if(b&&b.property_id!==pid) throw new Error('That buyer belongs to another home');
    if(!b){ if(!['mirror','ai','tim'].includes(x.kind)) throw new Error('Say where the buyer came from'); if(x.removed===true) continue; b={id:x.id,property_id:pid,kind:x.kind,name:'',who:'',why:'',uses:[],chosen:false,position:0,premium:null,premium_why:'',note:'',removed_at:null,created_at:now()}; rows.push(b); }
    if('name' in x) b.name=one(T(x.name,80,"A buyer's name")); if('who' in x) b.who=T(x.who,600,'Who they are'); if('why' in x) b.why=T(x.why,600,'Why this home'); if('note' in x) b.note=T(x.note,1000,'The private note'); if('premium_why' in x) b.premium_why=T(x.premium_why,200,"Why they'd pay a premium");
    if('uses' in x) b.uses=U(x.uses); if('chosen' in x) b.chosen=x.chosen===true; if('position' in x) b.position=Math.min(100,Math.max(0,Math.trunc(+x.position))); if('premium' in x) b.premium=typeof x.premium==='number'?Math.min(10,Math.max(1,Math.trunc(x.premium))):null; if('removed' in x) b.removed_at=x.removed===true?(b.removed_at||now()):null;
    b.updated_at=now(); b.updated_by=me; }
  const live=rows.filter(b=>b.property_id===pid&&!b.removed_at); if(live.filter(b=>b.kind==='mirror').length>1) throw new Error('duplicate key value violates unique constraint "buyer_profiles_one_mirror"');
  if(live.filter(b=>b.kind!=='mirror').length>5) throw new Error('Up to five buyers, besides the person they had in mind');
  Object.assign(n,{version:n.version+1,last_save:a.p_save||null,updated_at:now(),updated_by:me}); DB.buyer_profiles=rows; if(fresh) BDP().push(n); else Object.assign(p,n); save();
  // mockLoseReply = 'agent_buyers_save': saved, but the reply is lost on the way back (clears itself)
  if(localStorage.getItem('mockLoseReply')==='agent_buyers_save'){ localStorage.removeItem('mockLoseReply'); return bad('Failed to fetch'); }
  return ok(Object.assign(bdJson(pid),{ok:true}));
  }catch(e){ return bad(e.message); } }
// doc-prefill's two Buyer development drafts (fn/buyer_plan_handler.ts): Tim only, one property, logged in ai_calls with no appraisal.
// buyersMode = 'off' | 'fail' | 'nothing'; buyersResult_buyers / buyersResult_summary = the cleaned result. mockBuyersAi: what was asked.
function buyersAiInvoke(o){ const b=o.body; localStorage.setItem('mockBuyersAi',JSON.stringify(b)); if(offline()) return Promise.resolve({data:null,error:{message:'Failed to fetch'}});
  if(!isAgentMe()) return fnErr(403,{error:'Not allowed'}); if(!(DB.properties||[]).some(p=>p.id===b.property_id)) return fnErr(404,{ok:false,error:'Property not found'});
  const m=localStorage.getItem('buyersMode'), part=b.part; if(!['buyers','summary'].includes(part)) return fnErr(400,{error:'Bad request'});
  if(m==='off') return ok({ok:false,reason:'off',message:"Drafting isn't switched on yet. Write it yourself for now."});
  if(part==='summary'&&!BDB().some(x=>x.property_id===b.property_id&&x.chosen&&!x.removed_at)) return ok({ok:false,reason:'nothing',message:'Choose at least one buyer first, so the draft has someone to speak to.'});
  if(m==='nothing') return ok({ok:false,reason:'nothing',message:"There's nothing to draft from yet."});
  (DB.ai_calls||=[]).push({id:DB.ai_calls.length+1,at:now(),purpose:part==='buyers'?'buyer development buyers':'buyer development summary',model:'claude-sonnet-5-5',ok:m!=='fail',files:0,appraisal_id:null,agent:S.user.email}); save();
  if(m==='fail') return ok({ok:false,reason:'failed',message:"The AI didn't give a usable draft this time. Try again, or write it yourself."});
  const dflt=part==='buyers'?{buyers:[{name:'The hands-on maker',who:'Someone who fixes, builds and restores, and has run out of room.',why:'The garage is the reason they come.',uses:[{space:'Garage',use:'A bench along the back wall and room for a project.'},{space:'Kitchen',use:'Coffee between jobs.'}],note:''},
      {name:'The weekend gardener',who:'Someone who wants beds in the sun and a table under a tree.',why:'The section gets the afternoon light.',uses:[{space:'Garden',use:'Raised beds along the north fence.'}],note:'The lawn is steep at the back.'},
      {name:'The city commuter',who:'Someone who works in town and comes home to the quiet.',why:'Ten minutes to the Octagon.',uses:[],note:''}],private_note:'',problems:[]}
    :{summary:'People who make things, and people who grow things.',headline:'To make, mend and grow at home',ad_line:'To those who measure a home by its garage: come and stand in this one.',shots:['The garage doors open, a project on the bench'],tips:['Clear the bench and leave one good tool out'],targets:['Car and craft clubs nearby'],private_note:'The bathroom is dated.',problems:[]};
  return ok({ok:true,part,result:JSON.parse(localStorage.getItem('buyersResult_'+part)||'null')||dflt}); }
// ── 073: one timeline per property (mirrors migrations/073_property_timeline.sql). The database's triggers start a timeline when a file
// is made, a seller lead names a place, or a place becomes a file, and close it for new owners (cycle_at); here tlSync does the same
// before every timeline call or read, which is what the page can see. Tim reads the six tables; nobody writes them directly; a seller
// reads only through vendor_timeline_read. Every stage move is a property_events row of kind 'timeline_stage'. 075 (the second pass): stage 4
// is Preparation, one reading for the seller and for Show the campaign (tlSellerView), a batch of steps off and back, "Offer fell over".
const TL_TABLES=['property_timelines','timeline_stages','timeline_methods','timeline_steps','timeline_templates','timeline_comments'];
const TL_RPCS=['agent_timeline_get','agent_timelines_brief','agent_timeline_move','agent_timeline_snooze','agent_timeline_stage_set','agent_timeline_dates','agent_timeline_step','agent_timeline_method','agent_timeline_segment','agent_timeline_whole','agent_timeline_clear_steps','agent_timeline_from_schedule','agent_timeline_comments_seen','agent_timeline_template_save','agent_timeline_template_archive','agent_timeline_show','agent_timeline_steps_remove','agent_timeline_steps_restore','agent_timeline_offer_fell','agent_timeline_offer_fell_undo','vendor_timeline_read','vendor_timelines_mine','vendor_timeline_comment',
  'agent_timeline_template_part','agent_campaign_part','agent_campaign_part_undo','agent_campaign_buyers_ok','agent_campaign_calendar_told','agent_campaign_package','agent_campaign_share','agent_campaign_show','vendor_campaign_read','agent_campaign_calendar_new'];   // 098: Your campaign
const TLT=()=>(DB.property_timelines||=[]), TLS=()=>(DB.timeline_stages||=[]), TLM=()=>(DB.timeline_methods||=[]), TLX=()=>(DB.timeline_steps||=[]), TLK=()=>(DB.timeline_comments||=[]);
const TL_ULT=['deadline','auction','tender','timed'], TL_METHODS=TL_ULT.concat(['priced','negotiation']);
const TL_SEED=[
  {key:'nurture',kind:'segment',name:'Nurture',blurb:'Capture and Warm: a follow-up every 4 to 6 weeks',stages:[1,2],parts:[],lengths:{},method:null,position:1,steps:[{stage:1,title:'Note how you met and what they said',day:0},{stage:2,title:'Follow-up call or text',day:0},{stage:2,title:'Follow-up: a recent sale near them',day:35},{stage:2,title:'Follow-up call or text',day:70},{stage:2,title:'Follow-up: how the market is going',day:105},{stage:2,title:'Follow-up call or text',day:140},{stage:2,title:'Check in on their timing',day:175}]},
  {key:'sale_deadline',kind:'segment',name:'Sale by deadline',blurb:'Preparation to Negotiate: a deadline 20 days after going live',updated_by:'migration 075',stages:[4,5,6],parts:[],lengths:{5:20},method:{method:'deadline',from:'end',day:0,time:'16:00'},position:2,steps:[{stage:4,title:'Photos and media',day:-5,from:'end'},{stage:4,title:'Your listing words and proofs, approved by you',day:-2,from:'end'},{stage:5,title:'Goes live online',day:0},{stage:5,title:'First open home',day:3,time:'11am'},{stage:5,title:'Your weekly report',day:5},{stage:5,title:'Second open home',day:10,time:'11am'},{stage:5,title:'Your weekly report',day:12},{stage:5,title:'Every buyer who came through followed up for an offer',day:-3,from:'end'},{stage:5,title:'Deadline closes',day:0,from:'end',time:'4pm'},{stage:6,title:'All offers presented: you decide to accept, decline or counter'}]},
  {key:'auction',kind:'segment',name:'Auction campaign',blurb:'Preparation to Negotiate: auction at the end of the campaign',updated_by:'migration 075',stages:[4,5,6],parts:[],lengths:{5:28},method:{method:'auction',from:'end',day:0,time:'11:00'},position:3,steps:[{stage:4,title:'Photos and media',day:-5,from:'end'},{stage:4,title:'Your listing words and proofs, approved by you',day:-2,from:'end'},{stage:5,title:'Goes live online',day:0},{stage:5,title:'First open home',day:3,time:'11am'},{stage:5,title:'Your weekly report',day:5},{stage:5,title:'Second open home',day:10,time:'11am'},{stage:5,title:'Your weekly report',day:12},{stage:5,title:'Pre-auction offers explained to you',day:-14,from:'end'},{stage:5,title:'Final open home',day:-4,from:'end',time:'11am'},{stage:5,title:'Auction day',day:0,from:'end',time:'11am'},{stage:6,title:'Bids and offers presented: you decide'}]},
  {key:'conditions',kind:'segment',name:'Conditions',blurb:"The buyers' conditions, to unconditional",stages:[7],parts:[],lengths:{7:14},method:null,position:4,steps:[{stage:7,title:'Agreement sent to both lawyers',day:0},{stage:7,title:"The buyers' building inspection",day:5},{stage:7,title:"The buyers' finance and LIM checked",day:-4,from:'end'},{stage:7,title:"The buyers' conditions met or waived: your sale is unconditional",day:0,from:'end'}]},
  {key:'settlement',kind:'segment',name:'Settlement',blurb:'Your settlement checklist, unconditional to commission received',stages:[8],parts:[],lengths:{8:42},method:null,position:5,steps:[{stage:8,title:'At unconditional: SOLD sign up, the sellers thanked, both lawyers told',day:0,hidden:true},{stage:8,title:'Two weeks out: check in with both lawyers',day:-14,from:'end',hidden:true},{stage:8,title:"About a week out: the buyers' pre-settlement inspection",day:-7,from:'end'},{stage:8,title:'Settlement day: your sale is complete',day:0,from:'end'},{stage:8,title:'Keys handed to the buyers',day:0,from:'end'},{stage:8,title:'Commission received',day:1,from:'end',hidden:true}]},
  {key:'residential',kind:'whole',name:'Residential home',blurb:'Nurture, Sale by deadline, Conditions, Settlement',stages:[],parts:['nurture','sale_deadline','conditions','settlement'],lengths:{3:14,4:21,5:20,7:14,8:42},method:null,position:6,steps:[]},
  {key:'larger',kind:'whole',name:'Larger or high-end',blurb:'6 to 8 week campaign, auction or tender',stages:[],parts:['nurture','auction','conditions','settlement'],lengths:{3:14,4:28,5:49,7:14,8:56},method:null,position:7,steps:[]},
  {key:'section',kind:'whole',name:'Section',blurb:'Campaign up to 6 months',stages:[],parts:['nurture','conditions','settlement'],lengths:{3:14,4:21,5:180,7:14,8:42},method:{method:'priced'},position:8,steps:[]},
  // 098: which part of Your campaign a segment belongs to, and eleven more for its four pickers
  {key:'light_tidy',kind:'segment',part:'prep',name:"Light tidy",blurb:"A tidy up and the garden, then ready",updated_by:'your campaign',stages:[4],parts:[],lengths:{4:10},method:null,position:9,steps:[{stage:4,title:"Tidy, clean and clear the benches",day:0},{stage:4,title:"Lawns and gardens tidied",day:4},{stage:4,title:"Walk through together before the photos",day:-7,from:"end"}]},
  {key:'declutter_style',kind:'segment',part:'prep',name:"Declutter and style",blurb:"Clear out, then style each room for the buyers you have in mind",updated_by:'your campaign',stages:[4],parts:[],lengths:{4:21},method:null,position:10,steps:[{stage:4,title:"Declutter, room by room",day:0},{stage:4,title:"Anything you won't need goes to storage",day:7},{stage:4,title:"Rooms styled for the buyers we have in mind",day:-8,from:"end"},{stage:4,title:"Walk through together before the photos",day:-7,from:"end"}]},
  {key:'repairs_first',kind:'segment',part:'prep',name:"Repairs first",blurb:"Small repairs and painting before the styling",updated_by:'your campaign',stages:[4],parts:[],lengths:{4:35},method:null,position:11,steps:[{stage:4,title:"List the repairs worth doing, and who will do them",day:0},{stage:4,title:"Repairs and painting done",day:-14,from:"end"},{stage:4,title:"Declutter and clean",day:-10,from:"end"},{stage:4,title:"Walk through together before the photos",day:-7,from:"end"}]},
  {key:'day_shoot',kind:'segment',part:'photos',name:"Day shoot",blurb:"Photos in good daylight",updated_by:'your campaign',stages:[4],parts:[],lengths:{},method:null,position:12,steps:[{stage:4,title:"Photos in good daylight",day:-5,from:"end"},{stage:4,title:"Photos ready for you to look over",day:-3,from:"end"}]},
  {key:'twilight',kind:'segment',part:'photos',name:"Twilight",blurb:"Daylight photos, and again at dusk",updated_by:'your campaign',stages:[4],parts:[],lengths:{},method:null,position:13,steps:[{stage:4,title:"Photos in good daylight",day:-6,from:"end"},{stage:4,title:"Twilight photos, lights on",day:-6,from:"end"},{stage:4,title:"Photos ready for you to look over",day:-3,from:"end"}]},
  {key:'drone_3d',kind:'segment',part:'photos',name:"Drone and 3D",blurb:"Daylight photos, the home from above and a 3D walk through",updated_by:'your campaign',stages:[4],parts:[],lengths:{},method:null,position:14,steps:[{stage:4,title:"Photos in good daylight",day:-6,from:"end"},{stage:4,title:"Drone photos, on a still day",day:-6,from:"end"},{stage:4,title:"3D walk through and floor plan",day:-5,from:"end"},{stage:4,title:"Photos and tour ready for you to look over",day:-3,from:"end"}]},
  {key:'deadline_4wk',kind:'segment',part:'market',name:"4-week deadline",blurb:"A deadline four weeks after going live",updated_by:'your campaign',stages:[4,5,6],parts:[],lengths:{5:28},method:{method:"deadline",from:"end",day:0,time:"16:00"},position:15,steps:[{stage:4,title:"Photos and media",day:-5,from:"end"},{stage:4,title:"Your listing words and proofs, approved by you",day:-2,from:"end"},{stage:5,title:"Goes live online",day:0},{stage:5,title:"First open home",day:3,time:"11am"},{stage:5,title:"Your weekly report",day:5},{stage:5,title:"Second open home",day:10,time:"11am"},{stage:5,title:"Your weekly report",day:12},{stage:5,title:"Third open home",day:17,time:"11am"},{stage:5,title:"Your weekly report",day:19},{stage:5,title:"Every buyer who came through followed up for an offer",day:-3,from:"end"},{stage:5,title:"Deadline closes",day:0,from:"end",time:"4pm"},{stage:6,title:"All offers presented: you decide to accept, decline or counter"}]},
  {key:'negotiation',kind:'segment',part:'market',name:"Negotiation",blurb:"Open to offers from the first day, with no finish date",updated_by:'your campaign',stages:[4,5,6],parts:[],lengths:{5:42},method:{method:"negotiation"},position:16,steps:[{stage:4,title:"Photos and media",day:-5,from:"end"},{stage:4,title:"Your listing words and proofs, approved by you",day:-2,from:"end"},{stage:5,title:"Goes live online",day:0},{stage:5,title:"First open home",day:3,time:"11am"},{stage:5,title:"Your weekly report",day:5},{stage:5,title:"Second open home",day:10,time:"11am"},{stage:5,title:"Your weekly report",day:12},{stage:5,title:"We look together at how it's going, and what to change",day:21},{stage:6,title:"Each offer brought to you as it comes: you decide"}]},
  {key:'section_campaign',kind:'segment',part:'market',name:"Section",blurb:"Bare land, priced, over a longer campaign",updated_by:'your campaign',stages:[4,5,6],parts:[],lengths:{5:90},method:{method:"priced"},position:17,steps:[{stage:4,title:"Boundaries marked and the section mown",day:0},{stage:4,title:"Photos and media",day:-5,from:"end"},{stage:4,title:"Your listing words and proofs, approved by you",day:-2,from:"end"},{stage:5,title:"Goes live online",day:0},{stage:5,title:"Builders and developers told",day:2},{stage:5,title:"Your weekly report",day:7},{stage:5,title:"We look together at how it's going, and what to change",day:28},{stage:6,title:"Each offer brought to you as it comes: you decide"}]},
  {key:'settlement_4wk',kind:'segment',part:'settle',name:"4-week settlement",blurb:"A quick settlement, four weeks from unconditional",updated_by:'your campaign',stages:[8],parts:[],lengths:{8:28},method:null,position:18,steps:[{stage:8,title:"About a week out: the buyers' pre-settlement inspection",day:-7,from:"end"},{stage:8,title:"Settlement day: your sale is complete",day:0,from:"end"},{stage:8,title:"Keys handed to the buyers",day:0,from:"end"},{stage:8,title:"Commission received",day:1,from:"end",hidden:true}]},
  {key:'settlement_long',kind:'segment',part:'settle',name:"Long settlement",blurb:"Three months from unconditional, for time to find the next home",updated_by:'your campaign',stages:[8],parts:[],lengths:{8:90},method:null,position:19,steps:[{stage:8,title:"Halfway: check in on your next home and the movers",day:-45,from:"end"},{stage:8,title:"About a week out: the buyers' pre-settlement inspection",day:-7,from:"end"},{stage:8,title:"Settlement day: your sale is complete",day:0,from:"end"},{stage:8,title:"Keys handed to the buyers",day:0,from:"end"},{stage:8,title:"Commission received",day:1,from:"end",hidden:true}]}];
Object.entries({sale_deadline:'market',auction:'market',settlement:'settle'}).forEach(([k,p])=>{ TL_SEED.find(x=>x.key===k).part=p; }); TL_SEED.forEach(x=>{ x.part=x.part||null; });
const TLG=()=>{ if(!DB.timeline_templates){ DB.timeline_templates=TL_SEED.map(x=>Object.assign({updated_by:'migration 073'},JSON.parse(JSON.stringify(x)),{archived_at:null,updated_at:now()})); } return DB.timeline_templates; };
const tlToday=()=>nzDay(now()), tlAdd=(d,n)=>{ const x=new Date(d+'T12:00:00Z'); x.setUTCDate(x.getUTCDate()+n); return x.toISOString().slice(0,10); }, tlDiff=(a,b)=>Math.round((Date.parse(b+'T12:00:00Z')-Date.parse(a+'T12:00:00Z'))/864e5);
const tlWord=iso=>{ const d=nzDay(iso); return +d.slice(8,10)+' '+['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][+d.slice(5,7)-1]; };
const tlDate=v=>{ if(v==null||v==='') return null; if(typeof v!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(v)||isNaN(Date.parse(v+'T12:00:00Z'))||new Date(v+'T12:00:00Z').toISOString().slice(0,10)!==v) throw new Error("That date doesn't look right"); return v; };
const tlInCycle=(pid,t)=>{ const p=PT().find(x=>x.id===pid)||{}; return !p.cycle_at||t>=p.cycle_at; };
// the legal stage counts only when reached in this round: strictly after cycle_at (agent_reopen_property sets cycle_at before the stage)
const tlStageNow=p=>!!p&&!!p.stage_at&&(!p.cycle_at||p.stage_at>p.cycle_at);
// this round's sellers only (timeline_party): is_property_party, and a current owner, or a party to an agreement or questions made since cycle_at
function tlParty(pid){ if(!propParty(pid)) return false; const me=S&&S.user, em=(me.email||'').toLowerCase();
  return PP().some(x=>x.property_id===pid&&(x.role||'owner')!=='former'&&(x.user_id===me.id||(x.email&&x.email.toLowerCase()===em)))
    ||(DB.agreements||[]).some(a=>a.property_id===pid&&!['ended','cancelled'].includes(a.status)&&tlInCycle(pid,a.created_at)&&partyOf(a.id))
    ||(DB.prelistings||[]).some(l=>l.property_id===pid&&l.status!=='closed'&&tlInCycle(pid,l.created_at)&&(l.user_id===me.id||(l.contact_email||'').toLowerCase()===em)); }
function tlSigns(pid){ const p=PT().find(x=>x.id===pid); if(!p) return []; const inC=t=>!!t&&tlInCycle(pid,t), out=[], first=(arr,k)=>arr.filter(x=>inC(x[k])).sort((a,b)=>a[k]<b[k]?-1:1)[0];
  const ep=t=>Math.floor(Date.parse(t)/1000), after=t=>tlAfterFall(TLT().find(o=>o.property_id===pid&&!o.closed_at),t);   // 075: nothing from before an offer fell over
  if(tlStageNow(p)&&p.stage==='settled') out.push({to:9,sign:'settled:'+ep(p.stage_at),words:'Settled '+tlWord(p.stage_at),at:p.stage_at});
  if(tlStageNow(p)&&p.stage==='live') out.push({to:5,sign:'live:'+ep(p.stage_at),words:'On the market since '+tlWord(p.stage_at),at:p.stage_at});
  if(tlStageNow(p)&&p.stage==='sold'&&after(p.stage_at)) out.push({to:8,sign:'sold:'+ep(p.stage_at),words:'Sold (unconditional) '+tlWord(p.stage_at),at:p.stage_at});
  if(tlStageNow(p)&&p.stage==='under_offer'&&after(p.stage_at)) out.push({to:7,sign:'under_offer:'+ep(p.stage_at),words:'Under offer with conditions since '+tlWord(p.stage_at),at:p.stage_at});
  let x=first((DB.property_offers||[]).filter(o=>o.property_id===pid&&!o.suspected_spam&&after(o.created_at)),'created_at'); if(x) out.push({to:6,sign:'offer:'+x.id,words:'First offer in '+tlWord(x.created_at),at:x.created_at});
  x=first((DB.agreements||[]).filter(a=>a.property_id===pid&&a.countersigned_at&&!['ended','cancelled'].includes(a.status)&&inC(a.created_at)),'countersigned_at'); if(x) out.push({to:4,sign:'countersigned:'+x.id,words:'Agency agreement countersigned '+tlWord(x.countersigned_at),at:x.countersigned_at});
  x=first((DB.agreements||[]).filter(a=>a.property_id===pid&&!['ended','cancelled'].includes(a.status)),'created_at'); if(x) out.push({to:3,sign:'agreement:'+x.id,words:'Agency agreement drafted '+tlWord(x.created_at),at:x.created_at});
  x=first((DB.prelistings||[]).filter(l=>l.property_id===pid&&l.status!=='closed'),'created_at'); if(x) out.push({to:3,sign:'prelisting:'+x.id,words:'Questions before we meet started '+tlWord(x.created_at),at:x.created_at});
  x=first((DB.first_visits||[]).filter(f=>f.property_id===pid),'started_at'); if(x) out.push({to:3,sign:'first_visit:'+x.id,words:'First visit '+tlWord(x.started_at),at:x.started_at});
  x=first((DB.appraisal_views||[]).filter(v=>v.property_id===pid),'created_at'); if(x) out.push({to:3,sign:'appraisal:'+x.id,words:'Appraisal started '+tlWord(x.created_at),at:x.created_at});
  x=first((DB.leads||[]).filter(l=>l.property_id===pid&&l.kind==='seller'&&l.connected_at),'connected_at'); if(x) out.push({to:2,sign:'connected:'+x.id,words:'Marked connected '+tlWord(x.connected_at),at:x.connected_at});
  return out; }
const tlReal=pid=>{ const p=PT().find(x=>x.id===pid)||{}; if(p.stage==='withdrawn'&&tlStageNow(p)) return 2; return Math.max(1,...tlSigns(pid).map(s=>s.to)); };
function tlSuggest(t){ if(t.closed_at) return null; const p=PT().find(x=>x.id===t.property_id)||{};
  if(p.stage==='withdrawn'&&tlStageNow(p)){ if(t.stage>=3&&t.stage<=8){ const k='withdrawn:'+Math.floor(Date.parse(p.stage_at)/1000); if(k!==t.snoozed) return {to:2,sign:k,words:'Withdrawn '+tlWord(p.stage_at),back:true,reason:'withdrawn'}; } return null; }
  const s=tlSigns(t.property_id).sort((a,b)=>b.to-a.to||(a.at>b.at?-1:a.at<b.at?1:a.sign<b.sign?-1:1))[0]; /* of several for one stage, the newest */ if(!s||s.to<=t.stage||s.sign===t.snoozed) return null; return {to:s.to,sign:s.sign,words:s.words,at:s.at,back:false}; }
const tlStage=(tid,n)=>TLS().find(s=>s.timeline_id===tid&&s.stage===n);
function tlStart(pid,by){ let t=TLT().find(x=>x.property_id===pid&&!x.closed_at); if(t) return t; const p=PT().find(x=>x.id===pid); if(!p) return null;
  const st=tlReal(pid), cyc=Math.max(0,...TLT().filter(x=>x.property_id===pid).map(x=>x.cycle))+1;
  t={id:uid(),property_id:pid,cycle:cyc,stage:st,stage_at:now(),target_kind:'none',target_date:null,open_ended:false,template_key:null,segments:[],snoozed:null,closed_at:null,created_at:now(),updated_at:now(),created_by:by||'',_cycle_at:p.cycle_at||null}; TLT().push(t);
  for(let n=1;n<=9;n++) TLS().push({timeline_id:t.id,stage:n,starts_on:null,ends_on:null,start_confirmed:false,end_confirmed:false,note:'',hidden:false,updated_at:now()});
  const leadAt=(DB.leads||[]).filter(l=>l.property_id===pid&&l.kind==='seller'&&tlInCycle(pid,l.created_at)).map(l=>l.created_at).sort()[0];
  let c1=leadAt||p.created_at||now(); if(p.cycle_at&&c1<p.cycle_at) c1=p.cycle_at; Object.assign(tlStage(t.id,1),{starts_on:nzDay(c1),start_confirmed:true});
  const firsts={}; tlSigns(pid).filter(s=>s.to<=st&&s.to!==6).forEach(s=>{ if(!firsts[s.to]||s.at<firsts[s.to]) firsts[s.to]=s.at; });
  Object.keys(firsts).map(Number).sort((a,b)=>a-b).forEach(n=>{ const prev=TLS().filter(s=>s.timeline_id===t.id&&s.stage<n&&s.starts_on).map(s=>s.starts_on).sort().pop(); const d=nzDay(firsts[n]); Object.assign(tlStage(t.id,n),{starts_on:prev&&prev>d?prev:d,start_confirmed:true}); });
  if(st===2&&p.stage==='withdrawn'&&tlStageNow(p)) Object.assign(tlStage(t.id,2),{starts_on:nzDay(p.stage_at),start_confirmed:true});
  if(st!==1&&st!==6){ const s=tlStage(t.id,st); if(!s.starts_on) Object.assign(s,{starts_on:tlToday(),start_confirmed:true}); }
  TLS().filter(s=>s.timeline_id===t.id&&s.stage<st&&s.stage!==6&&s.starts_on).forEach(s=>{ const nx=TLS().filter(b=>b.timeline_id===t.id&&b.stage>s.stage&&b.stage<=st&&b.starts_on).map(b=>b.starts_on).sort()[0]; if(nx) Object.assign(s,{ends_on:nx,end_confirmed:true}); });
  return t; }
// the triggers, as the page can see them: a file or a seller lead's place gets one; new owners close it and start a fresh one
function tlSync(){ let ch=false; PT().forEach(p=>{ const open=TLT().find(x=>x.property_id===p.id&&!x.closed_at);
    if(open&&p.cycle_at&&open._cycle_at!==p.cycle_at){ open.closed_at=now(); tlStart(p.id,meEmail()); ch=true; return; }
    if(!open&&(!p.profile_only||(DB.leads||[]).some(l=>l.property_id===p.id&&l.kind==='seller'))){ tlStart(p.id,meEmail()); ch=true; } });
  // like the triggers, this touches the timeline tables only: the stored copy takes just those, nothing else held in memory
  if(ch){ let ls={}; try{ ls=JSON.parse(localStorage.getItem('mockdb')||'{}')||{}; }catch(_){ ls={}; } ['property_timelines','timeline_stages','timeline_steps','timeline_methods','timeline_templates'].forEach(k=>{ if(DB[k]) ls[k]=DB[k]; }); localStorage.setItem('mockdb',JSON.stringify(ls)); } }
// 075: is this time after the last offer on that timeline fell over? (always, when none has)
const tlAfterFall=(t,at)=>!t||!t.offer_fell_at||Date.parse(at)>Date.parse(t.offer_fell_at);
// 075: everything on a timeline that a change can touch (timeline_state), and whether "Offer fell over" can still be put back exactly
const tlState=t=>{ const cut=(o,...k)=>{ const c=JSON.parse(JSON.stringify(o)); k.concat(['updated_at','_old_day']).forEach(x=>delete c[x]); return c; }, by=k=>(a,b)=>a[k]<b[k]?-1:1, mine=x=>x.timeline_id===t.id;
  return JSON.parse(JSON.stringify({timeline:Object.assign({offer_fell_at:null},cut(t,'removed_batch','campaign_package','campaign_shared_at','campaign_shared_by','campaign_buyers_ok_at','campaign_undo','campaign_owner_new')),stages:TLS().filter(mine).sort(by('stage')).map(x=>Object.fromEntries(Object.entries(cut(x)).sort((a,b)=>a[0]<b[0]?-1:1))),steps:TLX().filter(mine).sort(by('id')).map(x=>Object.assign({old_offer:false},cut(x))).map(x=>Object.fromEntries(Object.entries(x).sort((a,b)=>a[0]<b[0]?-1:1))),methods:TLM().filter(mine).sort(by('position')).map(x=>cut(x))})); };
const tlFellClean=t=>{ const f=(t.removed_batch||{}).fell; return !!f&&f.after===JSON.stringify(tlState(t))&&!(DB.offer_agreements||[]).some(g=>g.property_id===t.property_id&&Date.parse(g.accepted_at)>Date.parse(t.offer_fell_at)); };
const tlTime=(a,b)=>(a.on_date||'9')<(b.on_date||'9')?-1:(a.on_date||'9')>(b.on_date||'9')?1:0;
function tlJson(t){ const p=PT().find(x=>x.id===t.property_id)||{}; const clean=o=>{ const c=Object.assign({offer_fell_at:null,campaign_package:null,campaign_shared_at:null,campaign_shared_by:null,campaign_buyers_ok_at:null},o); delete c._cycle_at; delete c.removed_batch; delete c.campaign_undo; delete c.campaign_owner_new; return c; };
  const sch=(DB.agreements||[]).filter(a=>a.property_id===t.property_id&&a.status==='countersigned'&&tlInCycle(t.property_id,a.created_at)&&Array.isArray(((a.config||{}).schedule||{}).phases)&&a.config.schedule.phases.length>=3).sort((a,b)=>(a.countersigned_at||'')<(b.countersigned_at||'')?1:-1)[0];
  const acc=(DB.offer_agreements||[]).filter(g=>g.property_id===t.property_id&&tlInCycle(t.property_id,g.accepted_at)&&tlAfterFall(t,g.accepted_at)).sort((a,b)=>a.accepted_at<b.accepted_at?1:-1)[0];
  return {timeline:clean(t),address:p.address,profile_only:!!p.profile_only,property_stage:p.stage,today:tlToday(),
    stages:TLS().filter(s=>s.timeline_id===t.id).sort((a,b)=>a.stage-b.stage).map(s=>{ const c=Object.assign({},s); delete c.time_round; delete c.ran_to; delete c.round_was; return c; }),
    steps:TLX().filter(x=>x.timeline_id===t.id).sort((a,b)=>a.stage-b.stage||((a.on_date||'9')<(b.on_date||'9')?-1:(a.on_date||'9')>(b.on_date||'9')?1:0)||a.position-b.position||(a.created_at<b.created_at?-1:1)).map(x=>{ const c=Object.assign({},x); delete c.time_round; delete c.round_was; return c; }),
    methods:TLM().filter(m=>m.timeline_id===t.id).sort((a,b)=>a.position-b.position).map(x=>Object.assign({},x)),
    comments:TLK().filter(c=>c.timeline_id===t.id).sort((a,b)=>a.at<b.at?1:-1).map(x=>Object.assign({},x)),
    suggestion:tlSuggest(t),
    cycles:TLT().filter(o=>o.property_id===t.property_id).sort((a,b)=>a.cycle-b.cycle).map(o=>({id:o.id,cycle:o.cycle,stage:o.stage,closed_at:o.closed_at,created_at:o.created_at})),
    schedule:sch?{agreement_id:sch.id,ref:sch.ref,countersigned_at:sch.countersigned_at,method:(sch.config||{}).method||null,phases:sch.config.schedule.phases.length,events:(sch.config.schedule.events||[]).length}:null,
    removed:t.removed_batch&&(t.removed_batch.steps||[]).length?{at:t.removed_batch.at,why:t.removed_batch.why,steps:t.removed_batch.steps.length}:null,
    fell:t.removed_batch&&t.removed_batch.fell?{at:t.removed_batch.fell.at,from:t.removed_batch.fell.from,to:t.removed_batch.fell.to,file:t.removed_batch.fell.file,clean:tlFellClean(t)}:null,
    accepted:acc?{agreement_date:acc.agreement_date,accepted_at:acc.accepted_at,settlement:(acc.terms||{}).settlement||null}:null}; }
const tlStepDay=(n,s,e,d,f)=>n===6||d==null?null:(f||'start')==='end'?(e?tlAdd(e,d):null):(s?tlAdd(s,d):null);
// template steps take their days from the bar again (none when the bar has none); Tim's own and changed steps move by the shift. A Campaign
// step put in after the campaign stopped (after_campaign) takes only a day still to come while the home is at Negotiate or later. A step
// moves only when the date it counts from changed (sc, ec: the start, the end; both unless said); until Negotiate, one with no date takes
// its day when either did
function tlDateSteps(tid,n,sc=true,ec=true){ const s=tlStage(tid,n), st=TLT().find(x=>x.id===tid).stage; TLX().filter(x=>x.timeline_id===tid&&x.stage===n&&!x.done_at&&x.tpl_day!=null&&!x.edited&&((x.tpl_from==='end'?ec:sc)||(!x.on_date&&st<=5&&(sc||ec)))).forEach(x=>{ const d=tlStepDay(n,s.starts_on,s.ends_on,x.tpl_day,x.tpl_from); tlDay(x,x.after_campaign&&st>=6&&d&&d<=tlToday()?null:d); }); }
function tlShiftSteps(tid,n,d){ if(d) TLX().filter(x=>x.timeline_id===tid&&x.stage===n&&x.on_date&&!x.done_at&&(x.tpl_day==null||x.edited)).forEach(x=>{ tlDay(x,tlAdd(x.on_date,d)); }); }
// 098, the time rounds (timeline_stages.time_round, timeline_steps.time_round; none: the first). tlDay: a step still to do that is given a new day
// belongs to the time round its stage is on now (the trigger timeline_round_day)
const tlRound=x=>(x&&x.time_round)||1;
// (and given back the day it had before, for an Undo, to the one it was: round_was)
function tlDay(x,d){ d=d||null; if(d!==(x.on_date||null)&&x.segment&&!x.done_at){ const w=x.round_was, r=tlRound(tlStage(x.timeline_id,x.stage)); if(w&&(w[0]||null)===d){ if(w[1]) x.time_round=w[1]; else delete x.time_round; delete x.round_was; } else if(d&&r>tlRound(x)){ x.round_was=[x.on_date||null,x.time_round||null]; x.time_round=r; } } x.on_date=d; }
// what is still to do and never changed by hand goes along into a stage's new time round (after: a changed one too, if its day is after that)
const tlAlong=(t,up,after)=>TLX().filter(x=>x.timeline_id===t.id&&up.includes(x.stage)&&x.segment&&!x.done_at&&(!x.edited||(after&&x.on_date&&x.on_date>after))).forEach(x=>{ x.time_round=tlRound(tlStage(t.id,x.stage)); delete x.round_was; });
// the campaign has run, this time round (timeline_on_market)
const tlOnMarket=(tid,n)=>n>=5||TLX().some(x=>x.timeline_id===tid&&x.stage===5&&x.segment&&x.done_at&&tlRound(x)===tlRound(tlStage(tid,5)));
// the triggers timeline_round_moved and timeline_round_dates, seen at the next call or straight after a move: what each timeline was (DB.tl_seen)
// against what it is now. Moved back: what it goes back over starts again. Left where it is with new dates: the day it was running to is kept
function tlSeen(only){ const seen=(DB.tl_seen||={}), td=tlToday(); let ch=false;
  TLT().filter(t=>!t.closed_at&&(!only||t===only)).forEach(t=>{ const S=n=>tlStage(t.id,n); if(!S(9)) return; const bars={}; for(let n=1;n<=9;n++) bars[n]=[S(n).starts_on||null,S(n).ends_on||null];
    const w=seen[t.id], is={stage:t.stage,at:t.stage_at,fell:w&&w.stage===t.stage?w.fell:t.offer_fell_at||null,bars}; if(w&&JSON.stringify(w)===JSON.stringify(is)) return; seen[t.id]=is; ch=true; if(!w) return;
    if(t.stage<w.stage){ const to=t.stage, here=nzDay(w.at)<td, been=[]; for(let n=to+1;n<=w.stage;n++) if((w.bars[n][0]&&w.bars[n][0]<td)||(n===w.stage&&here)) been.push(n);
      const c=S(5), a=w.bars[5][0], ran=tlOnMarket(t.id,c.ran_to==='infinity'?0:w.stage)&&(!a?here:a<td||(!!c.ran_to&&a>c.ran_to)); let up=[];
      if(to<=4&&ran&&(to<4||w.stage>4)) up=[4,5,6]; else if(to<4&&been.includes(4)) up=[4];
      if(to<=3){ const any=up.length||been.length; if(to<3&&any) up.push(1,2); if(w.stage>=3&&any) up.push(3); }
      if(to<7&&w.stage>6&&(been.includes(7)||been.includes(8)||is.fell!==w.fell)) up.push(7,8); if(been.includes(9)) up.push(9);
      up.forEach(n=>{ S(n).time_round=tlRound(S(n))+1; }); for(let n=1;n<=9;n++){ delete S(n).ran_to; delete S(n).round_was; } tlAlong(t,up.filter(n=>is.fell===w.fell||n<7||n>8)); return; }
    [1,2,3,5].forEach(n=>{ const s=S(n), [a,b]=w.bars[n], [c,e]=bars[n]; if(a===c&&b===e) return; const was=s.round_was||[], top=was[was.length-1], push=()=>{ s.round_was=was.slice(-39).concat([[a,b,s.ran_to||null]]); };
      if(top&&top[0]===c&&top[1]===e){ if(top[2]) s.ran_to=top[2]; else delete s.ran_to; if(was.length>1) s.round_was=was.slice(0,-1); else delete s.round_was; return; }   // put back (Undo): as it was
      if(s.ran_to==='infinity'){ if(!e||e>=td){ push(); delete s.ran_to; } return; }
      if(((a&&a<td)||s.ran_to)&&(w.stage===n||(n===5&&tlOnMarket(t.id,w.stage)))) push(), s.ran_to=[s.ran_to,b||td,e,n<5?tlAdd(td,-1):null].filter(Boolean).sort()[0]; }); });
  return ch; }
// Campaign's dates changed (timeline_follow_finish): the running method takes Campaign's start (or loses it) when it had none or sat on
// the old start; a proposed finish on the end follows it (same NZ time of day); a cleared end clears a proposed finish; an end given to
// an undated Campaign gives a template's ultimatum run with no finish its proposed finish from the template (day, from, time). From
// Negotiate on, no finish is worked out that lands today (or before it, when the end given is today): Campaign's end is only the day it
// stopped. to: the stage a move is going to; a jump over a started Campaign ends it today and leaves its finish as it was
function tlFollowFinish(tid,oldEnd,ne,oldStart,to){ const td=tlToday(); const c=tlStage(tid,5); const run=TLM().find(z=>z.timeline_id===tid&&!z.ended_on);
  if(run&&(!run.starts_on||run.starts_on===oldStart)&&run.starts_on!==tlRunStart(tid,c.starts_on,false)) run.starts_on=tlRunStart(tid,c.starts_on,false);   // never overlapping an ended run
  if(ne===oldEnd||(ne&&to>=6)) return;
  if(!oldEnd&&ne){ if(!run||run.finish_at||!run.segment||!TL_ULT.includes(run.method)) return; const g=TLG().find(x=>x.key===run.segment&&x.kind==='segment'&&x.method&&typeof x.method==='object'); if(!g) return;
    const d=g.method.day||0, from=g.method.from||'end'; const fin=from==='end'?tlFinish(tlAdd(ne,d),g.method.time):c.starts_on?tlFinish(tlAdd(c.starts_on,d),g.method.time):null;
    const st=to!=null?to:TLT().find(x=>x.id===tid).stage, gone=fin&&st>=6&&nzDay(fin)<=td&&(ne===td||nzDay(fin)===td);
    if(fin&&!gone&&!(run.starts_on&&nzDay(fin)<run.starts_on)) Object.assign(run,{finish_at:fin,finish_basis:'proposed'}); return; }
  const m=run; if(!m||m.finish_basis!=='proposed') return;
  if(!ne){ m.finish_at=null; m.finish_basis=null; return; }
  if(oldEnd&&m.finish_at&&nzDay(m.finish_at)===oldEnd){ const hm=new Date(m.finish_at).toLocaleTimeString('en-NZ',{timeZone:'Pacific/Auckland',hour:'2-digit',minute:'2-digit',hour12:false}).replace(/^24/,'00'); m.finish_at=tlFinish(tlAdd(oldEnd,tlDiff(oldEnd,ne)),hm); } }
// on or off, a whole number: anything else refused in plain words, as timeline_bool and timeline_int do
const tlBool=(v,w)=>{ if(v==null) return null; if(typeof v!=='boolean') throw new Error(w); return v; };
const tlInt=(v,lo,hi,w)=>{ if(v==null) return null; if(typeof v!=='number'||Math.round(v)!==v||v<lo||v>hi) throw new Error(w); return v; };
const tlFinish=(day,time)=>{ const [h,m]=(time||'16:00').split(':').map(Number); const guess=Date.parse(day+'T'+String(h).padStart(2,'0')+':'+String(m||0).padStart(2,'0')+':00Z'); for(const off of [13,12]){ const t=new Date(guess-off*36e5).toISOString(); if(nzDay(t)===day&&new Date(t).toLocaleTimeString('en-NZ',{timeZone:'Pacific/Auckland',hour:'2-digit',minute:'2-digit',hour12:false}).replace(/^24/,'00')===String(h).padStart(2,'0')+':'+String(m||0).padStart(2,'0')) return t; } return new Date(guess-13*36e5).toISOString(); };
// 098 timeline_round_open: a template goes on and the home was left where it was: is it for the next time round? The stage's new start is after
// the day it had been running to, or the campaign's end has gone by with the home still On the market
function tlRoundOpen(t,g){ const td=tlToday(); (t.stage<=3?[t.stage,5]:[5]).forEach(k=>{ const grp=k===5?[4,5,6]:k===3?[3]:[1,2], s=tlStage(t.id,k), mine=x=>x.timeline_id===t.id&&grp.includes(x.stage)&&!!x.segment;
    if(!g.steps.some(x=>grp.includes(x.stage))) return; const wait=s.ran_to==='infinity', moved=!!s.ran_to&&!wait&&!!s.starts_on&&s.starts_on>s.ran_to;
    const past=!moved&&!wait&&t.stage===5&&k===5&&!!s.ends_on&&s.ends_on<td&&TLX().some(x=>mine(x)&&(x.done_at||x.edited)&&tlRound(x)===tlRound(tlStage(t.id,x.stage))); if(!moved&&!past) return;
    const ran=moved?s.ran_to:s.ends_on; grp.forEach(n=>{ const y=tlStage(t.id,n); y.time_round=tlRound(y)+1; delete y.ran_to; delete y.round_was; }); if(past) s.ran_to='infinity'; tlAlong(t,grp,ran); }); }
// 098 timeline_segment_steps: a template's steps, each once for the time round its stage is on. Here already: one with that number that is the same
// step (stage, words and day; or, changed since, the same place in the template), one left by another template that has come off, or one he hid,
// whichever time round. A Conditions or Settle step from before an offer fell over, before there were time rounds, doesn't count. only: that one
// step; again: only in stages started again since. From Negotiate on the campaign has stopped: a Campaign step put in now that would land today
// or earlier never happened, so no date
function tlSegSteps(t,g,by,only,again){ let n=0; const used=[], td=tlToday(), T=v=>String(v).trim().slice(0,200), D=v=>v==null?null:v, is=(x,s)=>x.stage===s.stage&&x.title===T(s.title)&&D(x.tpl_day)===D(s.day)&&x.tpl_from===(s.from||'start');
  g.steps.forEach((s,i)=>{ const ttl=T(s.title), sd=D(s.day), fr=s.from||'start', st=s.stage, deal=st===7||st===8, hd=!!s.hidden&&st>=3&&st<=8; if(only&&ttl!==only) return;
    const r=tlStage(t.id,st), rd=tlRound(r), late=(st===4||st===5)&&t.stage>=6; let dy=tlStepDay(st,r.starts_on,r.ends_on,s.day,s.from);
    const nowIs=x=>tlRound(x)===rd&&!(deal&&!x.time_round&&t.offer_fell_at&&Date.parse(x.created_at)<=Date.parse(t.offer_fell_at));
    const ok1=x=>x.segment!==g.key?nowIs(x)&&is(x,s)&&!t.segments.includes(x.segment)&&(!!x.done_at||!!x.edited)
      :(nowIs(x)||(x.hidden&&!hd&&!x.done_at&&!deal))&&(is(x,s)||(x.position===i&&(x.stage===st||x.edited)&&(x.title===ttl||(D(x.tpl_day)===sd&&x.tpl_from===fr))&&!g.steps.some(e=>is(x,e))));
    const twin=TLX().filter(x=>x.timeline_id===t.id&&x.segment&&!used.includes(x.id)&&ok1(x)).sort((x,y)=>(y.segment===g.key)-(x.segment===g.key)||nowIs(y)-nowIs(x)||is(y,s)-is(x,s)||(y.position===i)-(x.position===i)||x.position-y.position)[0];
    if(twin){ used.push(twin.id); return; }
    const gr=n=>n<=2?1:n===3?3:n<=6?4:n<=8?7:9; if(again&&!TLX().some(x=>x.timeline_id===t.id&&x.segment&&(x.segment===g.key||!t.segments.includes(x.segment))&&gr(x.stage)===gr(st)&&tlRound(x)<rd)) return;
    if(late&&dy&&dy<=td) dy=null;
    const row={id:uid(),timeline_id:t.id,stage:st,title:ttl,on_date:dy,after_campaign:late,at_time:s.time||'',done_at:null,done_by:null,hidden:hd,segment:g.key,tpl_day:sd,tpl_from:fr,edited:false,position:i,created_at:now(),updated_at:now(),created_by:by,time_round:rd}; TLX().push(row); used.push(row.id); n++; });
  return n; }
function tlSegPut(t,key,by){ const g=TLG().find(x=>x.key===key&&x.kind==='segment'&&!x.archived_at); if(!g) throw new Error("That template isn't on your list"); const again=t.segments.includes(key), old=x=>x.timeline_id===t.id&&x.segment&&(x.segment===key||!t.segments.includes(x.segment))&&tlRound(x)<tlRound(tlStage(t.id,x.stage));
  tlRoundOpen(t,g); if(again&&!TLX().some(old)) return 0; let n=0; tlTplCheck({steps:g.steps,method:g.method});
  n=tlSegSteps(t,g,by,null,again); if(again&&!n) return 0;
  const m=g.method&&g.method.method; if(m&&!TLM().some(x=>x.timeline_id===t.id&&!x.ended_on)){ const r=tlStage(t.id,5); let fin=null; const d=g.method.day||0, from=g.method.from||'end';
    if(TL_ULT.includes(m)){ if(from==='end'&&r.ends_on) fin=tlFinish(tlAdd(r.ends_on,d),g.method.time); else if(from==='start'&&r.starts_on) fin=tlFinish(tlAdd(r.starts_on,d),g.method.time); }
    const so=tlRunStart(t.id,r.starts_on); if(fin&&(Date.parse(fin)<=Date.now()||(t.stage>=6&&nzDay(fin)<=tlToday())||(so&&nzDay(fin)<so))) fin=null;   // a new run's proposed finish is still to come, never before it starts; from Negotiate on, never today (the day the campaign stopped)
    TLM().push({id:uid(),timeline_id:t.id,position:Math.max(0,...TLM().filter(x=>x.timeline_id===t.id).map(x=>x.position))+1,method:m,starts_on:so,finish_at:fin,finish_basis:fin?'proposed':null,ended_on:null,ended_how:null,pause_until:null,segment:key,created_at:now(),created_by:by}); }
  if(!again) t.segments=t.segments.concat([key]); return n; }
function tlSegOff(t,key){ const before=TLX().length; DB.timeline_steps=TLX().filter(x=>!(x.timeline_id===t.id&&x.segment===key&&!x.done_at&&!x.edited)); const n=before-DB.timeline_steps.length;
  TLM().filter(m=>m.timeline_id===t.id&&m.segment===key&&!m.ended_on&&['specified','agreed'].includes(m.finish_basis)).forEach(m=>{ m.segment=null; });   // Tim's finish date stays
  tlRunOff(t.id,key); t.segments=t.segments.filter(k=>k!==key); return n; }
// a template's open run comes off (timeline_run_off). Really run is judged from the run: started before today, and Campaign really
// started (the home at Campaign or later, or Campaign's start confirmed on or before today; a back move below Campaign has already ended
// every run that started before that day, and planned again one that started that day). One that ran: from Conditions on it is only untied; before that it ends on its finish day or today, whichever is
// first, never before it started, marked as changed, a proposed finish still to come gone with it. One that hasn't run is deleted. A run
// with a finish date Tim specified or agreed is never touched. key null: any template's.
function tlRunOff(tid,key){ const td=tlToday(), t=TLT().find(x=>x.id===tid); const m=TLM().find(x=>x.timeline_id===tid&&!x.ended_on&&x.segment&&(key==null||x.segment===key)&&!['specified','agreed'].includes(x.finish_basis)); if(!m) return;
  const c=tlStage(tid,5), st=t?t.stage:0;
  const ran=!!m.starts_on&&m.starts_on<td&&(st>=5||(!!c&&c.start_confirmed&&!!c.starts_on&&c.starts_on<=td));
  if(ran&&st>=7){ m.segment=null; return; }
  if(ran){ let end=m.finish_at?nzDay(m.finish_at):td; if(end>td) end=td; if(end<m.starts_on) end=m.starts_on; const fut=m.finish_at&&Date.parse(m.finish_at)>Date.now();
    Object.assign(m,{ended_on:end,ended_how:'changed',segment:null,finish_at:fut?null:m.finish_at,finish_basis:fut?null:m.finish_basis}); }
  else DB.timeline_methods=TLM().filter(x=>x!==m); }
// a run's start (timeline_run_start): never on or before the day an earlier run ended; a new run (isNew, the default) after one that
// ended never starts before today
function tlRunStart(tid,d,isNew){ if(!d) return null; const e=TLM().filter(x=>x.timeline_id===tid&&x.ended_on).map(x=>tlAdd(x.ended_on,1)).sort().pop(); let r=e&&e>d?e:d; if(e&&isNew!==false&&tlToday()>r) r=tlToday(); return r; }
function tlTake(id){ const t=TLT().find(x=>x.id===id); if(!t) throw new Error("That timeline isn't here"); if(t.closed_at) throw new Error('This timeline is from an earlier round of owners, so it is kept as it was'); return t; }
function tlTplCheck(p){ const steps=p.steps||[]; if(!Array.isArray(steps)||steps.length>80) throw new Error('A template holds up to 80 steps');
  steps.forEach(s=>{ if(!s||typeof s!=='object'||typeof s.stage!=='number'||typeof s.title!=='string') throw new Error('Each step needs a stage and words'); tlInt(s.stage,1,9,'Each step sits in one of the nine stages');
    if(!s.title.trim()||s.title.trim().length>200) throw new Error('Each step needs words (up to 200 letters)'); tlInt(s.day,-400,400,"A step's day is a whole number of days, up to 400");
    if(s.from!=null&&!['start','end'].includes(s.from)) throw new Error('A step counts from the start or the end of its stage'); if(s.time!=null&&(typeof s.time!=='string'||s.time.length>20)) throw new Error("A step's time is short, like 11am");
    tlBool(s.hidden,'Hide from seller is on or off'); });
  Object.entries(p.lengths||{}).forEach(([k,v])=>{ if(!/^[1-9]$/.test(k)||k==='6'||typeof v!=='number'||v<1||v>400||Math.round(v)!==v) throw new Error("Each stage's length is a whole number of days, 1 to 400 (Negotiate has none)"); });
  if(p.method&&typeof p.method==='object'&&!Array.isArray(p.method)){ const m=p.method; if(!TL_METHODS.includes(m.method)) throw new Error('Choose a sale method');
    tlInt(m.day,-400,400,"The method's day is a whole number of days, up to 400");
    if('from' in m&&!['start','end'].includes(m.from)) throw new Error('The finish counts from the start or the end of the campaign');
    if('time' in m&&(typeof m.time!=='string'||!/^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(m.time))) throw new Error('The finish time looks like 16:00'); } }
// 075: these steps off, kept exactly as they were as the timeline's last batch (timeline_steps_off); all or nothing
function tlStepsOff(t,list,why,segs,by){ if(!Array.isArray(list)||!list.length) throw new Error('Choose the steps to remove'); const ids=[...new Set(list)], mine=TLX().filter(x=>x.timeline_id===t.id&&ids.includes(x.id));
  if(mine.length!==ids.length) throw new Error("One of those steps isn't on this timeline, so nothing was removed");
  t.removed_batch={at:now(),by,why,steps:mine.slice().sort((x,y)=>x.stage-y.stage||tlTime(x,y)||x.position-y.position).map(x=>JSON.parse(JSON.stringify(x))),segments:segs}; DB.timeline_steps=TLX().filter(x=>!mine.includes(x)); return mine.length; }
// what a seller may see (timeline_seller_view), one rule for vendor_timeline_read and agent_timeline_show: stages 3 to 8, no notes, nothing
// hidden, no date on Negotiate, and Conditions and Settlement dates only while an offer that hasn't fallen over is accepted
function tlSellerView(t){ const td=tlToday(), pid=t.property_id, p=PT().find(x=>x.id===pid)||{}, h5=tlStage(t.id,5).hidden;
  const acc=t.stage>=7&&(DB.offer_agreements||[]).some(g=>g.property_id===pid&&tlInCycle(pid,g.accepted_at)&&tlAfterFall(t,g.accepted_at));
  return {property_id:pid,address:p.address,today:td,offer_accepted:acc,stage:Math.max(3,Math.min(t.stage,8)),at_stage:t.stage>=3&&t.stage<=8?t.stage:null,
    stages:TLS().filter(s=>s.timeline_id===t.id&&s.stage>=3&&s.stage<=8&&!s.hidden).sort((x,y)=>x.stage-y.stage).map(s=>{ const deal=s.stage===7||s.stage===8, off=deal&&!acc;
      // a grey ghost's steps show no date; with "No date yet", a later stage whose unconfirmed date has gone by reads as a ghost too
      // (at Conditions with an accepted offer, Settle loses only the past start and the day of a step not done that has gone by). An
      // accepted offer counts only at Conditions or later: one that fell over shows none of its dates (old_offer: a step whose day was its)
      const late=!!t.open_ended&&acc&&s.stage>t.stage&&deal&&!!s.starts_on&&s.starts_on<td&&!s.start_confirmed&&!!s.ends_on&&s.ends_on>=td;
      const gh=!late&&s.stage>t.stage&&((!s.starts_on&&!s.ends_on)||(!!t.open_ended&&(s.starts_on||s.ends_on)<td&&!(s.starts_on?s.start_confirmed:s.end_confirmed)));
      return {stage:s.stage,starts_on:off||gh||late?null:s.starts_on,ends_on:off||gh?null:s.ends_on,start_confirmed:s.start_confirmed,end_confirmed:s.end_confirmed,happened:s.stage<=t.stage,by_offer:off,
        steps:TLX().filter(x=>x.timeline_id===t.id&&x.stage===s.stage&&!x.hidden).sort((x,y)=>tlTime(x,y)||x.position-y.position).map(x=>{ const no=x.stage===6||off||gh||(late&&!x.done_at&&!!x.on_date&&x.on_date<td)||(deal&&!!x.old_offer); return {title:x.title,on_date:no?null:x.on_date,at_time:no||!x.on_date?'':x.at_time,done:!!x.done_at}; })}; }),
    methods:h5?[]:TLM().filter(m=>m.timeline_id===t.id).sort((x,y)=>x.position-y.position).map(m=>({method:m.method,starts_on:m.starts_on,finish_at:TL_ULT.includes(m.method)?m.finish_at:null,ended_on:m.ended_on,pause_until:m.pause_until}))}; }
// 098 campaign_seller_view: the timeline's own answer, this round's shot list, and what is in the package: never a price, the band, the
// Trade Me line that gives it away, or an extra whose name reads like a price (campaign_extra_priced)
const CP_PARTS=['prep','photos','market','settle'], CP_WHICH='Choose Preparation, Photos and media, On the market or Offers and settlement';
// the database's own rule, piece for piece: every number has to be known for something else, or the name is held back. campaign-extras-cases.js
// is the one list both are tested on
const CP_BIG='(eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million)', CP_WORD=`(one|two|three|four|five|six|seven|eight|nine|ten|${CP_BIG})`, CP_NUM=`(\\d{1,3}(,\\d{3})+|\\d+|${CP_WORD}([ -](and )?${CP_WORD})*)`,
  CP_SORT='((letterbox|colour|printed|glossy|a[0-6]|dl|3d|extra|large|small|professional|twilight|drone|aerial|social|street|corflute|sale|directional) ){0,3}',
  CP_THING='(flyers?|brochures?|letters?|postcards?|cards?|leaflets?|booklets?|magazines|posters|prints|copies|homes|households|letterboxes|signs|signboards|boards|photoboards|flags|banners|photos?|images?|videos|clips|reels|posts|stories|ads|emails|words|views|impressions)';
const CP_KNOWN=[String.raw`\b360 ?(°|degrees?\b)`,String.raw`\b360 (virtual )?(tours?|videos?|photos?|views?|walk)\b`,String.raw`\b[48] ?k (video|drone|film|footage|photo|tour|walk)`,String.raw`\b(video|film|footage|drone)s?,? (in )?[48] ?k\b`,
  String.raw`\b([12]?\d|3[01])(st|nd|rd|th)?( of)? (jan(uary)?|feb(ruary)?|mar(ch)?|apr(il)?|may|june?|july?|aug(ust)?|sept?(ember)?|oct(ober)?|nov(ember)?|dec(ember)?)\b`,String.raw`\b\d{1,2}(st|nd|rd|th)\b`,String.raw`\b(1[0-2]|[1-9])([:.][0-5]\d)? ?(am|pm)\b`,
  String.raw`\b\d+(\.\d+)? ?(mm|cm|m)? ?x ?\d+(\.\d+)? ?(mm|cm|m|metres?)\b`,String.raw`\b\d+ ?(mm|cm|m2|sqm)\b`,String.raw`\b\d{1,2}[ -]?(m|km|metres?)\b`,String.raw`\b1 ?[/⁄] ?[248]\b`,
  String.raw`\b\d{1,2}(\.\d)?[ -]?(seconds?|secs?|minutes?|mins?|sided)\b`,String.raw`\b([1-9]|1\d|2[0-4])(\.\d)?[ -]?(hours?|hrs?)\b`,String.raw`\b([1-9]|[12]\d|3[01]|60|90)[ -]?(days?|weeks?|months?)\b`,String.raw`\b([1-9]|[1-3]\d|4[0-8])[ -]?pages?\b`,
  `\\b${CP_NUM} ?(x )?${CP_SORT}${CP_THING}\\b`,`\\b${CP_THING} ?x ?${CP_NUM}\\b`,String.raw`\ba[0-6]\b`,String.raw`\b[23]d\b`,String.raw`\bmp4\b`,String.raw`\b(720|1080)p\b`,String.raw`(^|[^\d.,:/])[1-9]\b(?![.,:/]?[\d|]| k\b)`].map(r=>new RegExp(r,'gi'));
function cpPriced(n){ let x=String(n||'').normalize('NFKC').replace(/\s+/g,' ');
  if(/[$£€¥¢%@]/.test(x)||/\b(per\s?cents?|percent(age)?s?|pct|gst|fees?|commissions?|costs?|costing|prices?|priced|pricing|discount(s|ed)?|dollars?|bucks|cents?|nzd|aud|charges?|charged|surcharges?|quoted?|rebates?|refunds?|deposits?)\b/i.test(x)
    ||new RegExp(`\\b${CP_NUM} ?(each|ea|apiece|per|grand)\\b`,'i').test(x)||new RegExp(`\\b${CP_NUM} ?(x )?${CP_SORT}${CP_THING} ?x ?\\d`,'i').test(x)) return true;
  x=x.replace(/\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?|spring|summer|autumn|winter)[.,]? (?:202[6-9]|203[0-5])\b(?![.,:/]?\d)/gi,'$1');   // a year straight after its month or season
  CP_KNOWN.forEach(r=>{ x=x.replace(r,'|'); }); return /\d/.test(x)||new RegExp(`\\b${CP_BIG}\\b`,'i').test(x); }
// was the buyer plan started with earlier owners (campaign_buyers_before)? Before this round; or none of today's owners was an owner then,
// though someone was on the file. A row given to someone else since (its name and its email), and a helper made an owner since, don't count
function cpBefore(t){ const b=(DB.buyer_plans||[]).find(x=>x.property_id===t.property_id), p=PT().find(x=>x.id===t.property_id)||{}; if(!b||!b.created_at) return false; const at=Date.parse(b.created_at), all=PP().filter(x=>x.property_id===t.property_id), ppl=all.filter(x=>x.created_at&&Date.parse(x.created_at)<=at&&!(Date.parse(((t.campaign_owner_new||{})[x.id]||{}).came)>at));
  if(t.campaign_buyers_ok_at&&(!p.cycle_at||Date.parse(t.campaign_buyers_ok_at)>Date.parse(p.cycle_at))) return false;
  const since=(x,k)=>{ const m=(t.campaign_owner_new||{})[x.id]||{}; return !!m[k]&&Date.parse(m[k])>at; }, then=x=>(x.role||'owner')==='owner'&&!(since(x,'name')&&since(x,'email'))&&!since(x,'owner');
  return !!(p.cycle_at&&at<=Date.parse(p.cycle_at))||ppl.length>0&&all.some(x=>x.role!=='contact')&&!ppl.some(then); }
// campaign_same_or_slip: the same words, or one letter added, dropped or changed, or two next to each other swapped; never the first letter
function cpSlip(a,b){ const c=v=>String(v||'').trim().replace(/\s+/g,' ').toLowerCase(); let x=c(a), y=c(b); if(x===y) return true; if(!x||!y||x[0]!==y[0]) return false;
  while(x&&y&&x[0]===y[0]){ x=x.slice(1); y=y.slice(1); } while(x&&y&&x[x.length-1]===y[y.length-1]){ x=x.slice(0,-1); y=y.slice(0,-1); }
  return (x.length<=1&&y.length<=1)||(x.length===2&&x===y[1]+y[0]); }
// campaign_same_owner: a slip, or a middle name added or left out. A trust's or company's name has every word the same, and any numbers always are
const CP_TRUST=/^(trusts?|trustees?|limited|company|co|inc|incorporated|corp|corporation|holdings?|partnership|estate|nominees?|properties|investments?|group|society|foundation|llp|lp)$/;
function cpSamePerson(a,b){ const dg=v=>String(v||'').replace(/\D/g,''), c=v=>String(v||'').replace(/[.,()'’]/g,'').trim().replace(/\s+/g,' ').toLowerCase().split(' ').map(w=>w==='ltd'?'limited':w); if(dg(a)!==dg(b)) return false; if(cpSlip(a,b)) return true;
  let x=c(a), y=c(b), i=1; if(x.join(' ')===y.join(' ')) return true; if(x.concat(y).some(w=>CP_TRUST.test(w))) return false; if(x.length>y.length) [x,y]=[y,x]; if(x.length<2||x[0]!==y[0]||x[x.length-1]!==y[y.length-1]) return false;
  return x.slice(1,-1).every(w=>{ let ok=false; while(!ok&&i<y.length-1){ ok=w===y[i]||(w.length===1&&y[i][0]===w)||(y[i].length===1&&w[0]===y[i]); i++; } return ok; }); }
function cpSellerView(t){ const p=t.campaign_package, b=(DB.buyer_plans||[]).find(x=>x.property_id===t.property_id);
  const cal=(DB.campaign_calendars||[]).find(k=>k.timeline_id===t.id);   // the calendar link's key, only while it is shared
  return Object.assign(tlSellerView(t),{shared:!!t.campaign_shared_at,calendar:t.campaign_shared_at&&cal?cal.key:null,shots:cpBefore(t)?[]:JSON.parse(JSON.stringify((b&&b.shots)||[])),
    package:p?{pkg:p.pkg,items:Object.fromEntries(Object.entries(p.items||{}).map(([k,v])=>[/^tm_/.test(k)?'tm':k,v])),extras:(p.extras||[]).filter(e=>e.name&&!cpPriced(e.name)).map(e=>({name:e.name}))}:null}); }
function cpShow(t){ const b=(DB.buyer_plans||[]).find(x=>x.property_id===t.property_id), bf=cpBefore(t), cal=(DB.campaign_calendars||[]).find(k=>k.timeline_id===t.id);
  return Object.assign(cpSellerView(t),{tim:{buyers_before:bf,buyers_ok:!!t.campaign_buyers_ok_at,shots_held:bf?((b&&b.shots)||[]).length:0,extras_held:(((t.campaign_package||{}).extras)||[]).map(e=>e.name).filter(cpPriced),link_off_at:(cal&&cal.off_at)||null}}); }
// the database's trigger campaign_person_off, seen at the next call: someone on the file last time who has since been set aside, deleted or
// replaced by someone else changes the shared calendar link's key, and an OK given for an earlier buyer plan is asked for again. It also notes
// when a row's name and its email were each given to someone else, and when a helper was made an owner (campaign_owner_new: times only)
function cpOffSeen(){ const was=(DB.campaign_ppl||={}); let ch=false;
  TLT().filter(t=>!t.closed_at&&(t.campaign_shared_at||t.campaign_buyers_ok_at||was[t.property_id]||(DB.buyer_plans||[]).some(b=>b.property_id===t.property_id))).forEach(t=>{ const lc=v=>String(v||'').trim().toLowerCase(), cur=Object.fromEntries(PP().filter(x=>x.property_id===t.property_id&&(x.role||'owner')!=='former').map(x=>[x.id,[lc(x.email),lc(x.legal_name),!!x.user_id,x.role||'owner']])), old=was[t.property_id];
    if(old) Object.keys(old).forEach(id=>{ const o=old[id], n=cur[id];
      if(n){ let nn=!!o[1]&&!cpSamePerson(o[1],n[1]), ne=!!o[0]&&!cpSlip(o[0],n[0]); if(!o[0]) ne=nn; else if(!o[1]) nn=ne; const mk=Object.assign({},nn?{name:now()}:{},ne?{email:now()}:{},o[3]==='contact'&&n[3]==='owner'?{owner:now()}:{});
        if(Object.keys(mk).length){ ch=true; const L=(t.campaign_owner_new||={}); L[id]=Object.assign({},L[id],mk); if((nn||ne)&&L[id].name&&L[id].email) t.campaign_buyers_ok_at=null; } }
      if(n&&(n[0]===o[0]||n[1]===o[1])) return; ch=true; if(!n) t.campaign_buyers_ok_at=null; if(!o[0]&&!o[2]) return; if(o[0]&&Object.values(cur).some(v=>v[0]===o[0])) return;
      const k=(DB.campaign_calendars||[]).find(x=>x.timeline_id===t.id); if(!k) return; Object.assign(k,{key:offerToken(),made_at:now(),off_at:now()});
      (DB.property_events||=[]).push({id:(DB.property_events||[]).length+1,property_id:t.property_id,agreement_id:null,at:now(),actor:meEmail()||'agent',kind:'campaign_calendar_new',detail:{timeline:t.id,cycle:t.cycle,why:'owner_off'}}); });
    if(JSON.stringify(old)!==JSON.stringify(cur)){ was[t.property_id]=cur; ch=true; } });
  if(ch) save(); }
async function tlRpc(name,a,me){
  if(offline()) return bad('Failed to fetch');
  const agent=isAgentMe(); tlSync(); TLG(); cpOffSeen();
  if(tlSeen()){ let ls={}; try{ ls=JSON.parse(localStorage.getItem('mockdb')||'{}')||{}; }catch(_){ ls={}; } ['tl_seen','property_timelines','timeline_stages','timeline_steps'].forEach(k=>{ if(DB[k]) ls[k]=DB[k]; }); localStorage.setItem('mockdb',JSON.stringify(ls)); }
  // the database's trigger (timeline_steps_redated), seen at the next call: a step given another day no longer carries a fallen offer's
  TLX().forEach(x=>{ if(x.old_offer&&'_old_day' in x&&x.on_date!==x._old_day){ x.old_offer=false; delete x._old_day; } });
  try{
  if(name.startsWith('agent_')&&!agent) return bad('Agent only');
  const by=meEmail(), td=tlToday();
  if(name==='agent_timeline_get'){ const t=a.p_timeline?TLT().find(x=>x.id===a.p_timeline&&x.property_id===a.p_property):TLT().find(x=>x.property_id===a.p_property&&!x.closed_at); return ok(t?tlJson(t):null); }
  if(name==='agent_timelines_brief'){ return ok(TLT().filter(t=>!t.closed_at&&(!a.p_properties||a.p_properties.includes(t.property_id))&&!propRemoved(t.property_id)).map(t=>{ const p=PT().find(x=>x.id===t.property_id)||{};
      return {timeline_id:t.id,property_id:t.property_id,address:p.address,stage:t.stage,profile_only:!!p.profile_only,link_off_at:((DB.campaign_calendars||[]).find(k=>k.timeline_id===t.id)||{}).off_at||null,suggestion:tlSuggest(t),comments:TLK().filter(c=>c.timeline_id===t.id&&!c.seen_at).sort((x,y)=>x.at<y.at?-1:1).map(c=>({id:c.id,name:c.name,words:c.words,stage:c.stage,at:c.at}))}; }).sort((x,y)=>(x.address||'')<(y.address||'')?-1:1)); }
  if(name==='agent_timeline_move'){ const t=tlTake(a.p_timeline), to=a.p_to, r=String(a.p_reason||'').trim(); if(!(to>=1&&to<=9)) return bad('Choose one of the nine stages'); if(to===t.stage) return bad('It is at that stage already');
    const fwd=to>t.stage; if(!fwd&&r.length<3) return bad('Going back needs a reason'); if(r.length>300) return bad('Keep the reason short (up to 300 letters)'); const sug=fwd?null:tlSuggest(Object.assign({},t,{stage:to,snoozed:null}));
    if(fwd){ const c0=Object.assign({},tlStage(t.id,5)); const o=tlStage(t.id,t.stage); if(t.stage!==6&&(!o.ends_on||!o.end_confirmed||o.ends_on>td)) Object.assign(o,{ends_on:o.starts_on&&o.starts_on>td?o.starts_on:td,end_confirmed:true});
      // a stage jumped over: one that had started ends today, its steps as they were; one that never started loses its dates, its steps too
      for(let k=t.stage+1;k<to;k++){ if(k===6) continue; const s=tlStage(t.id,k); if(s.starts_on&&s.starts_on<=td){ if(!s.ends_on||s.ends_on>td) Object.assign(s,{ends_on:td,end_confirmed:true}); } else if(s.starts_on||s.ends_on) Object.assign(s,{starts_on:null,ends_on:null,start_confirmed:false,end_confirmed:false}); if(!s.starts_on) tlDateSteps(t.id,k); }
      if(to!==6){ const s=tlStage(t.id,to), past=!!s.ends_on&&s.ends_on<td; Object.assign(s,{starts_on:td,start_confirmed:true}); if(past) s.ends_on=null; tlDateSteps(t.id,to,true,past); }
      // Campaign's dates changed on the way into it or over it: the sale method follows them (leaving Campaign never moves it); a jump
      // over Campaign takes off a template's run with no start and no finish Tim set; moving into Campaign starts a later run today, a
      // pause still ahead ending today, and a proposed finish already gone by is worked out again from its template, or cleared
      const c1=tlStage(t.id,5); if(t.stage<5&&(c1.starts_on!==c0.starts_on||c1.ends_on!==c0.ends_on)) tlFollowFinish(t.id,c0.ends_on||null,c1.ends_on||null,c0.starts_on||null,to);
      if(t.stage<5&&to>5) DB.timeline_methods=TLM().filter(m=>!(m.timeline_id===t.id&&!m.ended_on&&m.segment&&!m.starts_on&&!['specified','agreed'].includes(m.finish_basis)));
      if(to===5){ const run=TLM().find(z=>z.timeline_id===t.id&&!z.ended_on); const past=()=>{ if(run&&run.finish_basis==='proposed'&&run.finish_at&&Date.parse(run.finish_at)<Date.now()) Object.assign(run,{finish_at:null,finish_basis:null}); };
        if(run&&run.starts_on&&run.starts_on>td){ run.starts_on=tlRunStart(t.id,td,false); if(run.pause_until&&run.pause_until>td) run.pause_until=TLM().some(e=>e.timeline_id===t.id&&e.ended_on&&e.ended_on>=td)?null:td; }
        past(); if(c1.ends_on) tlFollowFinish(t.id,null,c1.ends_on,null); past(); } }
    else { // a back move from Campaign or later to below it: a run running since before today stops today (its finish day if that came
      // first), kept as it ran, changed and untied; a proposed finish still to come goes. One that only started today (a mis-tap undone the
      // same day) keeps today as its start, its template and finish. One planned later or with no start is left as planned
      if(t.stage>=5&&to<5){ TLM().filter(m=>m.timeline_id===t.id&&!m.ended_on&&m.starts_on&&m.starts_on<td).forEach(m=>{ let end=m.finish_at?nzDay(m.finish_at):td; if(end>td) end=td; if(end<m.starts_on) end=m.starts_on;
          const fut=m.finish_basis==='proposed'&&m.finish_at&&Date.parse(m.finish_at)>Date.now(); Object.assign(m,{ended_on:end,ended_how:'changed',segment:null,finish_at:fut?null:m.finish_at,finish_basis:fut?null:m.finish_basis}); }); }
      // the stage it goes back to runs on, from today if it had no start (a stage jumped over lost its dates); Negotiate never takes a date
      TLS().filter(s=>s.timeline_id===t.id&&s.stage>to).forEach(s=>{ s.start_confirmed=false; s.end_confirmed=false; });
      const land=tlStage(t.id,to), nostart=!land.starts_on&&to!==6; Object.assign(land,{ends_on:null,end_confirmed:false}); if(nostart) Object.assign(land,{starts_on:td,start_confirmed:true});
      // back to Campaign or earlier: Campaign steps put in after it stopped are ordinary steps again; onto Campaign, they take their days now
      if(t.stage>=6&&to<=5) TLX().filter(x=>x.timeline_id===t.id&&x.after_campaign).forEach(x=>{ x.after_campaign=false; if(to===5&&!x.done_at&&x.tpl_day!=null&&!x.edited) { const own=tlStage(t.id,x.stage); x.on_date=tlStepDay(x.stage,own.starts_on,own.ends_on,x.tpl_day,x.tpl_from); } });   // each from its own stage (Preparation or Campaign)
      if(nostart){ tlDateSteps(t.id,to);
        if(to===5) tlFollowFinish(t.id,null,null,null); }   // back onto Campaign, dated just now: a running method with no start takes its start
      // "No date yet": a later stage that only started today (a mis-tap) is a dateless ghost again, its steps too; back below Campaign, a run
      // that only started today loses its start, keeping its template and finish. One that started before today keeps its dates. Back to
      // Conditions or Negotiate, Conditions and Settle keep an end today or still to come and the steps counted from it (at Negotiate for
      // Tim only); an end that is today on a stage already left is the day the move out of it put there, so it goes
      if(t.open_ended){ TLS().filter(s=>s.timeline_id===t.id&&s.stage>to&&s.starts_on===td).forEach(s=>{ Object.assign(s,{starts_on:null,ends_on:to>=6&&(s.stage===7||s.stage===8)&&s.ends_on&&s.ends_on>=td&&(s.ends_on>td||s.stage>=t.stage)?s.ends_on:null}); tlDateSteps(t.id,s.stage,true,!s.ends_on); });
        if(to<5) TLM().filter(m=>m.timeline_id===t.id&&!m.ended_on&&m.starts_on===td).forEach(m=>{ m.starts_on=null; }); } }
    t.snoozed=!fwd&&sug&&!sug.back?sug.sign:fwd?null:t.snoozed;
    (DB.property_events||=[]).push({id:(DB.property_events||[]).length+1,property_id:t.property_id,agreement_id:null,at:now(),actor:by,kind:'timeline_stage',detail:{timeline:t.id,cycle:t.cycle,from:t.stage,to,direction:fwd?'forward':'back',reason:r||null,sign:a.p_sign||null}});
    Object.assign(t,{stage:to,stage_at:now(),updated_at:now()}); tlSeen(t); save(); return ok({ok:true,stage:to}); }
  if(name==='agent_timeline_snooze'){ const t=tlTake(a.p_timeline); if(!a.p_sign||a.p_sign.length<3) return bad("That sign doesn't look right"); t.snoozed=a.p_sign; save(); return ok(null); }
  if(name==='agent_timeline_stage_set'){ const t=tlTake(a.p_timeline), n=a.p_stage, p=a.p||{}; if(!(n>=1&&n<=9)) return bad('Choose one of the nine stages'); const s=tlStage(t.id,n);
    const ns='starts_on' in p?tlDate(p.starts_on):s.starts_on, ne='ends_on' in p?tlDate(p.ends_on):s.ends_on;
    if(n===6&&(ns||ne)) return bad("Offers can't be promised, so Negotiate never takes a date"); if(ns&&ne&&ne<ns) return bad("The end can't come before the start");
    if('note' in p&&(typeof p.note!=='string'||p.note.length>2000)) return bad('Keep the note under 2,000 letters');
    const hd=tlBool(p.hidden,'Hide from seller is on or off'), sc=tlBool(p.start_confirmed,'Confirmed is on or off'), ec=tlBool(p.end_confirmed,'Confirmed is on or off'), ss=tlBool(p.shift_steps,'Move the steps is on or off');
    if(hd&&(n<3||n>8)) return bad('The seller never sees this stage anyway');
    const sh=ss&&s.starts_on&&ns?tlDiff(s.starts_on,ns):0, oldEnd=s.ends_on, oldStart=s.starts_on;
    Object.assign(s,{start_confirmed:'start_confirmed' in p?!!sc:ns!==s.starts_on?false:s.start_confirmed,end_confirmed:'end_confirmed' in p?!!ec:ne!==s.ends_on?false:s.end_confirmed,starts_on:ns,ends_on:ne,note:'note' in p?p.note:s.note,hidden:'hidden' in p?!!hd:s.hidden,updated_at:now()});
    tlShiftSteps(t.id,n,sh); tlDateSteps(t.id,n,(ns||null)!==(oldStart||null),(ne||null)!==(oldEnd||null)); if(n===5) tlFollowFinish(t.id,oldEnd,ne,oldStart); t.updated_at=now(); tlSeen(t); save(); return ok(Object.assign({},s)); }
  if(name==='agent_timeline_dates'){ const t=tlTake(a.p_timeline), list=a.p_stages||[]; if(!Array.isArray(list)||list.length>9) return bad('Nothing to save');
    const snap=JSON.stringify(DB);
    try{ for(const x of list){ if(!x||typeof x!=='object'||typeof x.stage!=='number') throw new Error('Each stage needs its number'); const n=tlInt(x.stage,1,9,'Choose one of the nine stages'); const s=tlStage(t.id,n); const ns='starts_on' in x?tlDate(x.starts_on):s.starts_on, ne='ends_on' in x?tlDate(x.ends_on):s.ends_on;
      if(n===6){ if(ns||ne) throw new Error("Offers can't be promised, so Negotiate never takes a date"); continue; } if(ns&&ne&&ne<ns) throw new Error("The end can't come before the start");
      const sh=typeof x.shift==='number'?tlInt(x.shift,-800,800,'That move is too far'):0, oldEnd=s.ends_on, oldStart=s.starts_on;
      // Undo: from before a stage move it is refused; the two ticks, the template steps' days and the running method go back as they were
      if('stage_at' in x&&x.stage_at!==t.stage_at) throw new Error("The home has moved stage since, so this can't be undone");
      const sc=tlBool(x.start_confirmed,'Confirmed is on or off'), ec=tlBool(x.end_confirmed,'Confirmed is on or off');
      Object.assign(s,{start_confirmed:sc!=null?sc:ns!==s.starts_on?false:s.start_confirmed,end_confirmed:ec!=null?ec:ne!==s.ends_on?false:s.end_confirmed,starts_on:ns,ends_on:ne,updated_at:now()});
      tlShiftSteps(t.id,n,sh); tlDateSteps(t.id,n,(ns||null)!==(oldStart||null),(ne||null)!==(oldEnd||null));
      if('steps' in x){ if(!Array.isArray(x.steps)||x.steps.length>400) throw new Error('Nothing to save'); x.steps.forEach(v=>{ const dy=tlDate((v||{}).on_date), y=TLX().find(z=>z.id===(v||{}).id&&z.timeline_id===t.id&&z.stage===n&&!z.done_at&&z.tpl_day!=null&&!z.edited); if(y) tlDay(y,dy); }); }
      if(n===5) tlFollowFinish(t.id,oldEnd,ne,oldStart);
      if(n===5&&x.method!=null){ const u=x.method; if(typeof u!=='object'||Array.isArray(u)) throw new Error("That sale method doesn't look right"); if(typeof u.id!=='string'||!/^[0-9a-f-]{36}$/i.test(u.id)) throw new Error("That sale method isn't here");
        const mst=tlDate(u.starts_on), fin=u.finish_at||null; if(fin&&(typeof fin!=='string'||isNaN(Date.parse(fin)))) throw new Error("That date and time don't look right");
        const z=TLM().find(y=>y.id===u.id&&y.timeline_id===t.id&&!y.ended_on), set=z&&['specified','agreed'].includes(z.finish_basis);
        if(z&&(!fin||TL_ULT.includes(z.method))&&(!set||(z.finish_at||null)===fin)) Object.assign(z,{starts_on:mst,finish_at:fin,finish_basis:fin?(set?z.finish_basis:'proposed'):null}); } }
      if(a.p_target){ const k=a.p_target.kind||'none'; if(!['none','sold','settled'].includes(k)) throw new Error('Choose sold, settled, or no date yet'); const d=tlDate(a.p_target.date); if(k!=='none'&&!d) throw new Error('Pick their date');
        const oe=tlBool(a.p_target.open_ended,'No date yet is on or off'); Object.assign(t,{target_kind:k,target_date:k==='none'?null:d,open_ended:k==='none'&&!!oe}); }
    }catch(e){ const back=JSON.parse(snap); Object.keys(DB).forEach(k=>delete DB[k]); Object.assign(DB,back); return bad(e.message); }
    t.updated_at=now(); tlSeen(t); save(); return ok(tlJson(t)); }
  if(name==='agent_timeline_step'){ const t=tlTake(a.p_timeline), p=a.p||{}, act=p.action;
    if(act==='add'){ if(typeof p.stage!=='number') return bad('Choose the stage for the step'); const n=tlInt(p.stage,1,9,'Choose one of the nine stages'); const ti=String(p.title||'').trim(); if(!ti||ti.length>200) return bad('Write the step (up to 200 letters)'); const d=tlDate(p.on_date);
      if(n===6&&d) return bad("Offers can't be promised, so Negotiate's steps have no date"); if(String(p.at_time||'').length>20) return bad('Keep the time short, like 11am');
      const hd=tlBool(p.hidden,'Hide from seller is on or off');
      const x={id:uid(),timeline_id:t.id,stage:n,title:ti,on_date:d,at_time:p.at_time||'',done_at:null,done_by:null,hidden:!!hd&&n>=3&&n<=8,segment:null,tpl_day:null,tpl_from:null,edited:false,position:Math.max(-1,...TLX().filter(y=>y.timeline_id===t.id&&y.stage===n).map(y=>y.position))+1,created_at:now(),updated_at:now(),created_by:by};
      TLX().push(x); save(); return ok(Object.assign({},x)); }
    const x=TLX().find(y=>y.id===p.id&&y.timeline_id===t.id); if(!x) return bad("That step isn't here");
    if(act==='tick'){ if(tlBool(p.done,'Ticked is on or off')){ x.done_at=x.done_at||now(); x.done_by=x.done_by||by; } else { x.done_at=null; x.done_by=null; } x.updated_at=now(); save(); return ok(Object.assign({},x)); }
    if(act==='remove'){ DB.timeline_steps=TLX().filter(y=>y!==x); save(); return ok({removed:x.id}); }
    if(act==='edit'){ const n='stage' in p?tlInt(p.stage,1,9,'Choose one of the nine stages'):x.stage; if(!(n>=1&&n<=9)) return bad('Choose one of the nine stages'); const hd=tlBool(p.hidden,'Hide from seller is on or off'); const d='on_date' in p?tlDate(p.on_date):x.on_date; if(n===6&&d) return bad("Offers can't be promised, so Negotiate's steps have no date");
      if('title' in p&&(!String(p.title||'').trim()||String(p.title).trim().length>200)) return bad('Write the step (up to 200 letters)'); if('at_time' in p&&String(p.at_time||'').length>20) return bad('Keep the time short, like 11am');
      x.stage=n; tlDay(x,d); Object.assign(x,{title:'title' in p?String(p.title).trim():x.title,at_time:'at_time' in p?(p.at_time||''):x.at_time,hidden:('hidden' in p?!!hd:x.hidden)&&n>=3&&n<=8,edited:true,updated_at:now()}); save(); return ok(Object.assign({},x)); }
    return bad('Choose add, edit, tick or remove'); }
  if(name==='agent_timeline_method'){ const t=tlTake(a.p_timeline), p=a.p||{}, m=p.method; if(!TL_METHODS.includes(m)) return bad('Choose a sale method');
    let fin=p.finish_at||null, fb=p.finish_basis||null; if(fin&&isNaN(Date.parse(fin))) return bad("That date and time don't look right");
    if(!TL_ULT.includes(m)){ if(fin) return bad('A priced sale or one by negotiation has no finish date'); fb=null; } else { if(fb&&!['specified','proposed','agreed'].includes(fb)) return bad('Say whether the date was specified, proposed or agreed'); fb=fin?(fb||'proposed'):null; }
    if(fin) fin=new Date(fin).toISOString();
    let cur=TLM().find(x=>x.timeline_id===t.id&&!x.ended_on);
    if(p.action==='set'){ const so=tlRunStart(t.id,'starts_on' in p?tlDate(p.starts_on):(cur&&cur.starts_on)||tlStage(t.id,5).starts_on,!cur);   // never overlapping an ended run
      if(cur) Object.assign(cur,{segment:cur.method===m&&(fb||'proposed')==='proposed'?cur.segment:null,method:m,finish_at:fin,finish_basis:fb,starts_on:so});
      else TLM().push(cur={id:uid(),timeline_id:t.id,position:Math.max(0,...TLM().filter(x=>x.timeline_id===t.id).map(x=>x.position))+1,method:m,starts_on:so,finish_at:fin,finish_basis:fb,ended_on:null,ended_how:null,pause_until:null,segment:null,created_at:now(),created_by:by});
      save(); return ok(Object.assign({},cur)); }
    if(p.action==='next'){ if(!cur) return bad('There is no method running to follow on from'); const ns=tlBool(p.no_sale,'No sale is on or off');
      // a run ends on its finish day or today, whichever is first, never before it started; one that hasn't started is changed, not ended
      if(cur.starts_on&&cur.starts_on>td) return bad("This method hasn't started yet, so it can't end. Change the method instead");
      let end=cur.finish_at?nzDay(cur.finish_at):td; if(end>td) end=td; if(cur.starts_on&&end<cur.starts_on) end=cur.starts_on; const pu=tlDate(p.pause_until); if(pu&&pu<=end) return bad('The pause ends after the campaign stopped');
      Object.assign(cur,{ended_on:end,ended_how:ns===false?'changed':'no_sale'}); const nx={id:uid(),timeline_id:t.id,position:cur.position+1,method:m,starts_on:pu||tlAdd(end,1),finish_at:fin,finish_basis:fb,ended_on:null,ended_how:null,pause_until:pu,segment:null,created_at:now(),created_by:by};
      TLM().push(nx); save(); return ok(Object.assign({},nx)); }
    return bad('Choose set or next'); }
  if(name==='agent_timeline_segment'){ const t=tlTake(a.p_timeline); let n; if(a.p_on) n=tlSegPut(t,a.p_key,by); else { if(!t.segments.includes(a.p_key)) return bad("That segment isn't on this home"); n=tlSegOff(t,a.p_key); } t.updated_at=now(); save(); return ok({ok:true,steps:n}); }
  if(name==='agent_timeline_whole'){ const t=tlTake(a.p_timeline), g=TLG().find(x=>x.key===a.p_key&&x.kind==='whole'&&!x.archived_at); if(!g) return bad("That template isn't on your list"); let n=0;
    // the method the template it replaces brought itself (a section's priced sale) goes, unless its finish date was specified or agreed
    if(t.template_key) tlRunOff(t.id,t.template_key);
    t.segments.slice().forEach(k=>{ if(!g.parts.includes(k)&&k!=='signed_schedule') tlSegOff(t,k); });
    g.parts.forEach(k=>{ if(TLG().some(x=>x.key===k&&x.kind==='segment'&&!x.archived_at)) n+=tlSegPut(t,k,by); });
    if(g.method&&['priced','negotiation'].includes(g.method.method)&&!TLM().some(x=>x.timeline_id===t.id&&!x.ended_on)) TLM().push({id:uid(),timeline_id:t.id,position:Math.max(0,...TLM().filter(x=>x.timeline_id===t.id).map(x=>x.position))+1,method:g.method.method,starts_on:tlRunStart(t.id,tlStage(t.id,5).starts_on),finish_at:null,finish_basis:null,ended_on:null,ended_how:null,pause_until:null,segment:a.p_key,created_at:now(),created_by:by});
    t.template_key=a.p_key; t.updated_at=now(); save(); return ok({ok:true,steps:n}); }
  if(name==='agent_timeline_clear_steps'){ const t=tlTake(a.p_timeline), before=TLX().length; DB.timeline_steps=TLX().filter(x=>!(x.timeline_id===t.id&&x.segment&&!x.done_at&&!x.edited));
    TLM().filter(m=>m.timeline_id===t.id&&m.segment&&!m.ended_on&&['specified','agreed'].includes(m.finish_basis)).forEach(m=>{ m.segment=null; });
    tlRunOff(t.id,null); Object.assign(t,{segments:[],template_key:null,updated_at:now()}); save(); return ok({ok:true,steps:before-DB.timeline_steps.length}); }
  if(name==='agent_timeline_from_schedule'){ const t=tlTake(a.p_timeline); const ag=(DB.agreements||[]).filter(x=>x.property_id===t.property_id&&x.status==='countersigned'&&tlInCycle(t.property_id,x.created_at)&&Array.isArray(((x.config||{}).schedule||{}).phases)&&x.config.schedule.phases.length>=3).sort((x,y)=>(x.countersigned_at||'')<(y.countersigned_at||'')?1:-1)[0];
    if(!ag) return bad('There is no signed campaign schedule to start from'); const ph=ag.config.schedule.phases, ev=Array.isArray(ag.config.schedule.events)?ag.config.schedule.events:[];
    const ls=ph[0].start, cs=ph[2].start; let ce=ev.map(e=>e.date).filter(d=>/^\d{4}-\d{2}-\d{2}$/.test(d||'')).sort().pop()||null; if(!ce||ce<cs) ce=(ph[3]||{}).start||null; if(ce&&ce<cs) ce=cs;
    if(ls&&cs&&ls<=cs){ const l=tlStage(t.id,4), sc=l.starts_on!==ls, ec=l.ends_on!==cs; Object.assign(l,{starts_on:ls,ends_on:cs,start_confirmed:true,end_confirmed:true}); tlDateSteps(t.id,4,sc,ec); }
    Object.assign(tlStage(t.id,5),{starts_on:cs,ends_on:ce,start_confirmed:true,end_confirmed:!!ce});
    // the template's campaign steps make way, and the Preparation ones of a template that brought campaign steps; an entry before the
    // campaign starts goes to Preparation, the rest to Campaign (075)
    const camp=k=>TLG().some(g=>g.key===k&&(g.stages||[]).includes(5));
    DB.timeline_steps=TLX().filter(x=>!(x.timeline_id===t.id&&(x.stage===5||(x.stage===4&&camp(x.segment)))&&x.segment&&x.segment!=='signed_schedule'&&!x.done_at&&!x.edited)); let n=0;
    if(!TLX().some(x=>x.timeline_id===t.id&&x.segment==='signed_schedule')){ ev.forEach(e=>{ const ti=String(e.title||'').trim(); if(ti&&ti.length<=200) TLX().push({id:uid(),timeline_id:t.id,stage:/^\d{4}-\d{2}-\d{2}$/.test(e.date||'')&&cs&&e.date<cs?4:5,title:ti,on_date:/^\d{4}-\d{2}-\d{2}$/.test(e.date||'')?e.date:null,at_time:String(e.time||'').slice(0,20),done_at:null,done_by:null,hidden:false,segment:'signed_schedule',tpl_day:null,tpl_from:null,edited:false,position:n++,created_at:now(),updated_at:now(),created_by:by}); });
      if(!t.segments.includes('signed_schedule')) t.segments=t.segments.concat(['signed_schedule']); }
    const mt=String((ag.config||{}).method||'').toLowerCase(); const m=/deadline/.test(mt)?'deadline':/auction/.test(mt)?'auction':/tender/.test(mt)?'tender':/timed/.test(mt)?'timed':/negotiat/.test(mt)?'negotiation':/price|asking/.test(mt)?'priced':null;
    if(m){ let fin=null; if(TL_ULT.includes(m)){ const re=new RegExp(m==='timed'?'timed|ends':m); const e=ev.filter(x=>re.test(String(x.title||'').toLowerCase())).sort((x,y)=>(x.date||'')<(y.date||'')?1:-1)[0];
        if(e){ const tm=String(e.time||''), mm=/^(\d{1,2})(?::(\d{2}))?\s*(am|pm)$/i.exec(tm.trim()); fin=tlFinish(e.date,mm?String((+mm[1]%12)+(/pm/i.test(mm[3])?12:0)).padStart(2,'0')+':'+(mm[2]||'00'):'16:00'); } }
      // a template's own run makes way (ended as it ran, if it has run); the schedule's own run, from an earlier start, is updated
      if(TLM().some(x=>x.timeline_id===t.id&&!x.ended_on&&x.segment&&x.segment!=='signed_schedule')) tlRunOff(t.id,null); const cur=TLM().find(x=>x.timeline_id===t.id&&!x.ended_on);
      if(cur) Object.assign(cur,{method:m,finish_at:fin,finish_basis:fin?'agreed':null,starts_on:tlRunStart(t.id,cs,false)});
      else TLM().push({id:uid(),timeline_id:t.id,position:Math.max(0,...TLM().filter(x=>x.timeline_id===t.id).map(x=>x.position))+1,method:m,starts_on:tlRunStart(t.id,cs),finish_at:fin,finish_basis:fin?'agreed':null,ended_on:null,ended_how:null,pause_until:null,segment:'signed_schedule',created_at:now(),created_by:by}); }
    // a template with none of its steps left here (and no method running from it) comes off the list
    t.segments=t.segments.filter(k=>k==='signed_schedule'||TLX().some(x=>x.timeline_id===t.id&&x.segment===k)||TLM().some(x=>x.timeline_id===t.id&&x.segment===k&&!x.ended_on));
    t.updated_at=now(); save(); return ok({ok:true,steps:n,agreement:ag.ref}); }
  if(name==='agent_timeline_comments_seen'){ let n=0; TLK().filter(c=>(a.p_ids||[]).includes(c.id)&&!c.seen_at).forEach(c=>{ const m=(DB.contact_messages||[]).find(x=>x.id===c.message_id); if(m&&!m.done_at){ m.done_at=now(); m.done_by=by; } c.seen_at=now(); c.seen_by=by; n++; }); save(); return ok(n); }
  if(name==='agent_timeline_template_save'){ const p=a.p||{}; let g=a.p_key?TLG().find(x=>x.key===a.p_key):null; if(a.p_key&&!g) return bad("That template isn't on your list");
    const kind=g?g.kind:(p.kind||'segment'); if(!['segment','whole'].includes(kind)) return bad('A template is a segment or a whole home');
    const nm=String(p.name!=null?p.name:(g?g.name:'')).trim(); if(!nm||nm.length>80) return bad('Give the template a name (up to 80 letters)'); if(String(p.blurb||'').length>200) return bad('Keep the description under 200 letters');
    tlTplCheck(p); let parts=null; if(kind==='whole'&&'parts' in p){ parts=p.parts; if(!Array.isArray(parts)||!parts.length||parts.some(k=>!TLG().some(s=>s.key===k&&s.kind==='segment'))) return bad('Choose at least one segment from your list'); }
    const stages=kind==='segment'&&'steps' in p?[...new Set(p.steps.map(s=>s.stage))].sort((x,y)=>x-y):null;
    if(!g){ if(kind==='whole'&&!parts) return bad('Choose at least one segment from your list'); let base=nm.toLowerCase().replace(/[^a-z0-9]+/g,'_').slice(0,30).replace(/^_+|_+$/g,''); if(base.length<2) base='template'; if(base==='signed_schedule') base='signed_schedule_template'; let k=base, i=1; while(TLG().some(x=>x.key===k)) k=base+'_'+(++i);
      g={key:k,kind,name:nm,blurb:p.blurb||'',stages:stages||[],parts:parts||[],part:null,lengths:p.lengths||{},steps:kind==='segment'?(p.steps||[]):[],method:p.method&&typeof p.method==='object'?p.method:null,position:Math.max(0,...TLG().map(x=>x.position))+1,archived_at:null,updated_at:now(),updated_by:by}; TLG().push(g); }
    else Object.assign(g,{name:nm,blurb:'blurb' in p?(p.blurb||''):g.blurb,stages:stages||g.stages,parts:parts||g.parts,lengths:'lengths' in p?(p.lengths||{}):g.lengths,steps:kind==='segment'&&'steps' in p?(p.steps||[]):g.steps,method:'method' in p?(p.method&&typeof p.method==='object'?p.method:null):g.method,updated_at:now(),updated_by:by});
    save(); return ok(JSON.parse(JSON.stringify(g))); }
  if(name==='agent_timeline_template_archive'){ const g=TLG().find(x=>x.key===a.p_key); if(!g) return bad("That template isn't on your list"); g.archived_at=a.p_on?(g.archived_at||now()):null; g.updated_at=now(); save(); return ok(null); }
  // the seller's side: is_property_party, stages 3 to 8 only, no notes, nothing hidden, no date on Negotiate, Conditions and Settlement by the offer
  if(name==='vendor_timeline_read'){ if(!a.p_property||!tlParty(a.p_property)) return bad('Not found'); const t=TLT().find(x=>x.property_id===a.p_property&&!x.closed_at); if(!t) return bad('Not found'); return ok(tlSellerView(t)); }
  // 075: Show the campaign, the same answer for Tim (null: no timeline)
  if(name==='agent_timeline_show'){ if(localStorage.getItem('mockShowBad')) return ok({}); const t=TLT().find(x=>x.property_id===a.p_property&&!x.closed_at); return ok(t?tlSellerView(t):null); }
  // 075: several steps off at once, all or nothing, and the last batch back exactly as it was
  if(name==='agent_timeline_steps_remove'){ const t=tlTake(a.p_timeline); const n=tlStepsOff(t,a.p_ids||[],'removed',[],by); t.updated_at=now(); save(); return ok({ok:true,removed:n}); }
  if(name==='agent_timeline_steps_restore'){ const t=tlTake(a.p_timeline), b=t.removed_batch; if(!b||!(b.steps||[]).length) return bad('There are no removed steps to put back');
    const gone=b.why==='offer_fell'||(!!t.offer_fell_at&&Date.parse(b.at)<Date.parse(t.offer_fell_at));
    b.steps.forEach(s=>TLX().push(Object.assign({},s,gone&&(s.stage===7||s.stage===8)&&s.on_date?{old_offer:true,_old_day:s.on_date}:{})));
    t.segments=t.segments.concat((b.segments||[]).filter(k=>!t.segments.includes(k))); t.removed_batch=null; t.updated_at=now(); save(); return ok({ok:true,restored:b.steps.length}); }
  // 075: "Offer fell over". Anything refused, the file's own stage included, leaves everything as it was
  if(name==='agent_timeline_offer_fell'){ const t=tlTake(a.p_timeline), p=PT().find(x=>x.id===t.property_id)||{}, w=String(a.p_words||'').trim(), ids=[...new Set(a.p_remove||[])], to=a.p_to;
    if(t.stage!==7&&t.stage!==8) return bad('An offer can only fall over once the home is at Conditions or Settle'); if(to!==5&&to!==6) return bad('Choose Campaign or Negotiate'); if(w.length>200) return bad('Keep the words short (up to 200 letters)');
    if(ids.some(i=>!TLX().some(x=>x.id===i&&x.timeline_id===t.id&&(x.stage===7||x.stage===8)))) return bad("One of those steps isn't a Conditions or Settle step on this timeline, so nothing was changed");
    let file=null; if(a.p_file_live&&p.stage!=='live'){ if(p.stage!=='under_offer') return bad("The file isn't marked Under offer, so it can't go back to On the market here. Nothing was changed");
      const r=await rpcInner('agent_set_stage',{pid:p.id,p_stage:'live',p_reason:'Offer fell over',p_confirmed:true}); if(r&&r.error) return bad("The file couldn't go back to On the market, so nothing was changed. "+r.error.message); file={from:'under_offer',to:'live'}; }
    const segs=t.segments.filter(k=>k==='conditions'||k==='settlement'||TLG().some(g=>g.key===k&&(g.stages||[]).length&&g.stages.every(n=>n===7||n===8)));
    const was=tlState(t), from=t.stage; let batch=t.removed_batch?Object.assign({},t.removed_batch):null; if(batch){ delete batch.fell; if(!Object.keys(batch).length) batch=null; }
    t.offer_fell_at=now(); let n=0; if(ids.length) n=tlStepsOff(t,ids,'offer_fell',segs,by);
    const mv=await tlRpc('agent_timeline_move',{p_timeline:t.id,p_to:to,p_reason:'Offer fell over'+(w?': '+w:''),p_sign:null},me); if(mv&&mv.error) return mv;
    t.segments=t.segments.filter(k=>!segs.includes(k));
    [7,8].forEach(k=>Object.assign(tlStage(t.id,k),{starts_on:null,ends_on:null,start_confirmed:false,end_confirmed:false}));
    const left=TLX().filter(x=>x.timeline_id===t.id&&(x.stage===7||x.stage===8)); left.forEach(x=>{ x.old_offer=!!x.done_at&&!!x.on_date; if(x.old_offer) x._old_day=x.on_date; if(!x.done_at) x.on_date=null; });
    t.removed_batch=Object.assign({},t.removed_batch||{},{fell:{at:now(),by,from,to,file,before:was,batch,after:JSON.stringify(tlState(t))}});
    save(); return ok({ok:true,stage:to,removed:n,kept:left.length,file}); }
  // 075: "It didn't fall over: put it all back", exactly, only while nothing on the timeline has changed since
  if(name==='agent_timeline_offer_fell_undo'){ const t=tlTake(a.p_timeline), f=(t.removed_batch||{}).fell; if(!f) return bad('There is no "Offer fell over" to undo here');
    if(!tlFellClean(t)) return bad("The timeline has changed since, so it can't all be put back as it was. Nothing was changed. You can still put the steps back, and move the stage yourself");
    const b=JSON.parse(JSON.stringify(f.before)), was=t.stage, other=x=>x.timeline_id!==t.id, late=x=>Object.assign(x,{updated_at:now()},x.old_offer?{_old_day:x.on_date}:{});
    DB.timeline_stages=TLS().filter(other).concat(b.stages.map(late)); DB.timeline_steps=TLX().filter(other).concat(b.steps.map(late)); DB.timeline_methods=TLM().filter(other).concat(b.methods);
    Object.assign(t,b.timeline,{removed_batch:f.batch||null,updated_at:now()}); delete (DB.tl_seen||{})[t.id]; tlSeen(t);   // put back, not changed
    (DB.property_events||=[]).push({id:(DB.property_events||[]).length+1,property_id:t.property_id,agreement_id:null,at:now(),actor:by,kind:'timeline_stage',detail:{timeline:t.id,cycle:t.cycle,from:was,to:t.stage,direction:'forward',reason:"The offer didn't fall over: put back as it was",sign:null}});
    save(); return ok({ok:true,stage:t.stage,file:f.file}); }
  if(name==='vendor_timelines_mine'){ if(!(me&&me.id)) return ok([]); return ok(PT().filter(p=>TLT().some(t=>t.property_id===p.id&&!t.closed_at)&&tlParty(p.id)).map(p=>({property_id:p.id,address:p.address,campaign:!!TLT().find(t=>t.property_id===p.id&&!t.closed_at).campaign_shared_at})).sort((x,y)=>(x.address||'')<(y.address||'')?-1:1)); }
  // ── 098: Your campaign (the same rules as the database's functions) ──
  if(name==='agent_timeline_template_part'){ if(a.p_part!=null&&!CP_PARTS.includes(a.p_part)) return bad(CP_WHICH); const g=TLG().find(x=>x.key===a.p_key&&x.kind==='segment'); if(!g) return bad("That template isn't on your list"); g.part=a.p_part||null; g.updated_at=now(); g.updated_by=by; save(); return ok(null); }
  if(name==='agent_campaign_part'){ if(!CP_PARTS.includes(a.p_part)) return bad(CP_WHICH); const t=tlTake(a.p_timeline), k=a.p_key||null; let n=0;
    if(k&&!TLG().some(g=>g.key===k&&g.part===a.p_part&&g.kind==='segment'&&!g.archived_at)) return bad("That template isn't on your list for this part");
    const was=tlState(t); let offPh=false, ph=0;
    t.segments.slice().forEach(x=>{ if(x!==k&&TLG().some(g=>g.key===x&&g.part===a.p_part)){ tlSegOff(t,x); if(a.p_part==='photos') offPh=true; } }); if(k) n=tlSegPut(t,k,by);
    // the photos plan names the shoot itself: the campaign's plain step makes way for it, and comes back when the photos plan comes off. The timeline's own last batch is left alone
    if(t.segments.some(x=>TLG().some(g=>g.key===x&&g.part==='photos'))){ const L=TLX().length; DB.timeline_steps=TLX().filter(x=>!(x.timeline_id===t.id&&x.title==='Photos and media'&&!x.done_at&&!x.edited&&TLG().some(g=>g.key===x.segment&&g.part==='market'))); ph=L-DB.timeline_steps.length; }
    else if(offPh) TLG().filter(g=>g.part==='market'&&t.segments.includes(g.key)).forEach(g=>tlSegSteps(t,g,by,'Photos and media'));
    const is=tlState(t), ch=JSON.stringify(is)!==JSON.stringify(was); const pick=ch?uid():null; if(ch) t.campaign_undo={id:pick,part:a.p_part,before:was,after:JSON.stringify(is)}; t.updated_at=now(); save(); return ok({ok:true,steps:n,photos:ph,undo:pick}); }
  if(name==='agent_campaign_part_undo'){ const t=tlTake(a.p_timeline), u=t.campaign_undo; if(!('p_pick' in a)) return bad('Could not find the function public.agent_campaign_part_undo'); if(!u) return bad('There is nothing to undo here');
    if(u.id!==a.p_pick) return bad("Another choice has been made since, perhaps on another device, so this one can't be undone. Nothing was changed. Open this page again to see what is there now");
    if(JSON.stringify(tlState(t))!==u.after) return bad("The timeline has changed since, so it can't all be put back as it was. Nothing was changed. You can choose the template again yourself");
    const b=JSON.parse(JSON.stringify(u.before)), other=x=>x.timeline_id!==t.id, late=x=>Object.assign(x,{updated_at:now()},x.old_offer?{_old_day:x.on_date}:{});
    DB.timeline_steps=TLX().filter(other).concat(b.steps.map(late)); DB.timeline_methods=TLM().filter(other).concat(b.methods); Object.assign(t,{segments:b.timeline.segments,campaign_undo:null,updated_at:now()});
    b.stages.forEach(s=>{ const y=tlStage(t.id,s.stage); ['time_round','ran_to','round_was'].forEach(k=>{ if(s[k]) y[k]=s[k]; else delete y[k]; }); }); save(); return ok({ok:true,part:u.part}); }
  if(name==='agent_campaign_buyers_ok'){ const t=tlTake(a.p_timeline); t.campaign_buyers_ok_at=a.p_on?now():null; save(); return ok({ok:true}); }
  if(name==='agent_campaign_calendar_told'){ const t=tlTake(a.p_timeline), k=(DB.campaign_calendars||[]).find(x=>x.timeline_id===t.id); if(k) k.off_at=null; save(); return ok(null); }
  if(name==='agent_campaign_package'){ const t=tlTake(a.p_timeline), p=a.p_package; let o=null; const obj=x=>!!x&&typeof x==='object'&&!Array.isArray(x), no="That package doesn't look right";
    if(p!=null){ if(!obj(p)||!obj(p.items||{})||!Array.isArray(p.extras||[])||!obj(p.quoted||{})) return bad(no); const K=/^[a-z0-9_]{1,30}$/;
      if(Object.entries(p.items||{}).some(([k,v])=>!K.test(k)||typeof v!=='number'||!Number.isInteger(v)||v<1||v>99)) return bad(no); if(Object.entries(p.quoted||{}).some(([k,v])=>!K.test(k)||typeof v!=='string'||v.length>20)) return bad('A quoted price is short, like $450');
      if((p.extras||[]).some(e=>!obj(e)||String(e.name||'').length>120||String(e.price||'').length>20)) return bad('Keep each extra item to 120 letters and a short price'); if((p.extras||[]).length>20) return bad('Up to 20 extra items');
      o={pkg:K.test(p.pkg||'')?p.pkg:null,band:K.test(p.band||'')?p.band:null,items:JSON.parse(JSON.stringify(p.items||{})),extras:(p.extras||[]).map(e=>({name:String(e.name||'').trim(),price:String(e.price||'').trim()})),quoted:JSON.parse(JSON.stringify(p.quoted||{})),override:String(p.override||'').trim().slice(0,20)};
      if(!Object.keys(o.items).length&&!o.extras.length) o=null; }
    // another device saved a different one since this screen read it (p_was): nothing is saved, and the newer one comes back
    if(!('p_was' in a)) return bad('Could not find the function public.agent_campaign_package'); const same=(x,y)=>apCanon(x||null)===apCanon(y||null), cur=t.campaign_package||null;
    if(!same(cur,a.p_was)&&!same(cur,o)) return ok({ok:false,stale:true,package:JSON.parse(JSON.stringify(cur))});
    t.campaign_package=o; save(); const drop=+localStorage.getItem('mockDropReply')||0; if(drop>0){ localStorage.setItem('mockDropReply',String(drop-1)); return netFail(); }   // saved, but the answer never comes back
    return ok({ok:true,package:o?JSON.parse(JSON.stringify(o)):null,held:((o&&o.extras)||[]).map(e=>e.name).filter(cpPriced)}); }
  if(name==='agent_campaign_share'){ const t=tlTake(a.p_timeline), on=!!a.p_on; if(on!==!!t.campaign_shared_at){ Object.assign(t,{campaign_shared_at:on?now():null,campaign_shared_by:on?by:null});
      (DB.property_events||=[]).push({id:(DB.property_events||[]).length+1,property_id:t.property_id,agreement_id:null,at:now(),actor:by,kind:on?'campaign_shared':'campaign_unshared',detail:{timeline:t.id,cycle:t.cycle}});
      DB.campaign_calendars=(DB.campaign_calendars||[]).filter(k=>k.timeline_id!==t.id); if(on) DB.campaign_calendars.push({timeline_id:t.id,key:offerToken(),made_at:now()}); }
    save(); return ok({ok:true,shared_at:t.campaign_shared_at||null}); }
  if(name==='agent_campaign_calendar_new'){ const t=tlTake(a.p_timeline), k=(DB.campaign_calendars||[]).find(x=>x.timeline_id===t.id); if(!t.campaign_shared_at||!k) return bad('Share the campaign with them first');
    Object.assign(k,{key:offerToken(),made_at:now(),off_at:null}); (DB.property_events||=[]).push({id:(DB.property_events||[]).length+1,property_id:t.property_id,agreement_id:null,at:now(),actor:by,kind:'campaign_calendar_new',detail:{timeline:t.id,cycle:t.cycle}});
    save(); return ok({ok:true,calendar:k.key}); }
  if(name==='agent_campaign_show'){ const t=TLT().find(x=>x.property_id===a.p_property&&!x.closed_at); return ok(t?cpShow(t):null); }
  if(name==='vendor_campaign_read'){ if(!a.p_property||!tlParty(a.p_property)) return bad('Not found'); const t=TLT().find(x=>x.property_id===a.p_property&&!x.closed_at&&x.campaign_shared_at); if(!t) return bad('Not found'); return ok(cpSellerView(t)); }
  if(name==='vendor_timeline_comment'){ const em=String((me&&me.email)||'').toLowerCase(); if(!em||!a.p_property||!tlParty(a.p_property)) return bad('Not found'); const t=TLT().find(x=>x.property_id===a.p_property&&!x.closed_at); if(!t) return bad('Not found');
    const w=String(a.p_words||'').trim(); if(!w||w.length>1000) return bad('Write your comment (up to 1,000 letters)'); const n=a.p_stage;
    if(n!=null&&(n<3||n>8||tlStage(t.id,n).hidden)) return bad('Choose a part of your timeline');
    if(TLK().filter(c=>c.from_email===em&&Date.parse(c.at)>Date.now()-864e5).length>=10) return bad('You have sent ten comments today. Please call or text Tim instead');
    const pp=PP().filter(x=>x.property_id===a.p_property&&(x.role||'owner')!=='former'&&String(x.email||'').toLowerCase()===em).sort((x,y)=>(x.position||0)-(y.position||0))[0];
    const nm=((pp&&((pp.pref_name||'').trim()||(pp.legal_name||'').trim()))||em.split('@')[0]).slice(0,80);
    const c={id:uid(),timeline_id:t.id,stage:n==null?null:n,from_email:em,name:nm,words:w,message_id:null,at:now(),seen_at:null,seen_by:null}; TLK().push(c);
    const ad=(PT().find(x=>x.id===a.p_property)||{}).address; const r=await siteRpc('contact_send',{p_name:nm,p_phone:'',p_message:('About the timeline for '+(ad||'their home')+': '+w).slice(0,1000),p_preferred:'email',p_appraisal:null,p_page:'Your timeline'},me);
    if(r&&!r.error&&r.data) c.message_id=r.data; save(); return ok({id:c.id,message_id:c.message_id}); }
  return bad('unknown '+name);
  }catch(e){ return bad(e.message); } }
// ── 086: Area reports (mirrors migrations/086_area_reports.sql). area_reports, area_report_copies and area_report_visits: Tim reads them
// (LEAD_TABLES); only these functions write, and a copy never changes. The door's functions (area_report_public_*) are the service role's:
// refused here. A test that needs a visit puts the row in DB.area_report_visits itself.
const AR_RPCS=['agent_area_report_new','agent_area_report_get','agent_area_report_save','agent_area_reports','agent_area_suburbs','agent_area_report_preview','agent_area_report_copy','agent_area_report_make','agent_area_report_sent','agent_area_report_link','agent_area_report_discard','agent_area_booking_save'];
const ARR=()=>(DB.area_reports||=[]), ARC=()=>(DB.area_report_copies||=[]), ARV=()=>(DB.area_report_visits||=[]);
const arGroups=()=>(DB.suburb_groups||[]).filter(g=>g.mode==='one_suburb').map(g=>({name:g.name,suburbs:(g.suburbs||[]).map(rsSub).slice().sort()}));
const arLow=s=>String(s||'').toLowerCase();
const arPerson=id=>personKept(id);   // person_kept (063)
function arExpand(list){ const G=arGroups(), out=[], has=x=>out.some(y=>arLow(y)===arLow(x)); (list||[]).forEach(s0=>{ const s=rsSub(String(s0||'').slice(0,80)); if(!s||has(s)) return; if(!/^\p{L}[\p{L} '().-]{0,59}$/u.test(s)) throw new Error("Check the suburb's name");
    out.push(s); const g=G.find(x=>x.suburbs.some(y=>arLow(y)===arLow(s))); if(g) g.suburbs.forEach(x=>{ if(!has(x)) out.push(x); }); }); if(out.length>16) throw new Error('That is too many suburbs. A report holds up to 16'); return out; }
function arUnits(list){ const G=arGroups(), out=[], done=[]; (list||[]).forEach(s=>{ if(done.includes(arLow(s))) return; const g=G.find(x=>x.suburbs.some(y=>arLow(y)===arLow(s)));
    if(!g){ out.push({name:s,words:s,suburbs:[s]}); done.push(arLow(s)); } else { const w=g.suburbs; out.push({name:g.name,words:w.length>1?w.slice(0,-1).join(', ')+' and '+w[w.length-1]:w[0],suburbs:w}); w.forEach(x=>done.push(arLow(x))); } }); return out; }
function arSalesAll(subs){ const {from,to}=apPastYear(), want=subs&&subs.map(arLow), cmp=(x,y)=>x<y?-1:x>y?1:0;
  return slRead('prospects').filter(s=>s.sold_on>=from&&s.sold_on<=to&&s.counts&&!s.left_out&&s.price>0&&(!want||want.includes(arLow(rsSub(s.suburb)))))
    .map(s=>({id:s.id,address:apSubName(s.address),suburb:rsSub(s.suburb),sold_on:s.sold_on,price:+s.price,bedrooms:s.bedrooms,floor_m2:s.floor_m2,land_m2:s.land_m2,days:s.days_to_sell,kind:s.kind==='home'&&+s.land_m2>5000?'acre':s.kind,photos:(s.photos||[]).map(p=>typeof p==='string'?p:p.path).filter(p=>/^sales\/[A-Za-z0-9/._-]{1,250}$/.test(p||'')&&!p.includes('..')),earlier:!!s.photos_earlier}))
    .sort((x,y)=>-cmp(x.sold_on,y.sold_on)||cmp(x.address,y.address)||x.price-y.price||cmp(x.id,y.id)); }
function arLines(r){ const f=+(r.subject||{}).floor_m2, P=r.choose_by==='price', lo=P?r.price_low:f*(100-r.floor_tol)/100, hi=P?r.price_high:f*(100+r.floor_tol)/100;
  return arSalesAll(r.suburbs).map(s=>{ const v=P?s.price:s.floor_m2, picked=lo!=null&&hi!=null&&v!=null&&v>=lo&&v<=hi; return Object.assign(s,{picked,ticked:picked&&!r.left_out.includes(s.id)}); }); }
const arListings=()=>PT().filter(p=>['signed','live','under_offer'].includes(p.stage)&&!p.profile_only).sort((x,y)=>x.created_at<y.created_at?-1:1);
const arOwnListing=(pid,adr)=>{ const k=slPropKey(adr); return arListings().some(p=>p.id===pid||(k&&slPropKey(p.address)===k)); };
const arLike=adr=>{ const t=window.APPR.addrParts(slFold(adr)), of=(a,b)=>a===b||a.startsWith(b+' '); return ((t.num&&t.street&&arListings().find(p=>{ const l=window.APPR.addrParts(slFold(p.address)); return l.num===t.num&&l.street&&(of(t.street,l.street)||of(l.street,t.street)); }))||{}).address||null; };   // area_report_like
function arSettled(r0){ const r=Object.assign({},r0); if(r.kind==='buyer'&&arOwnListing(r.property_id,(r.subject||{}).address)) r.own_listing=true; if(r.own_listing) Object.assign(r,{choose_by:'floor',price_low:null,price_high:null}); return r; }   // area_report_settled
const arAsk=r=>r.kind==='buyer'&&r.own_listing==null&&!!(r.subject||{}).address;
const arFacts=pid=>{ const out={}; [['pBed','bedrooms'],['pFloor','floor_m2'],['pLand','land_m2']].forEach(([k,f])=>{ const c=PRF().find(x=>x.property_id===pid&&x.key===k), v=c&&FV().find(x=>x.id===c.value_id), n=v?+String(v.value).replace(/[^0-9.]/g,''):0; if(n>0) out[f]=n; }); return out; };
const arNewest=r=>ARC().filter(c=>c.report_id===r.id).sort((x,y)=>y.version-x.version)[0]||null;
const arCode=r=>{ let h=7, o=''; for(let i=0;i<14;i++){ for(const ch of r.id+i) h=(h*31+ch.charCodeAt(0))>>>0; o+='ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'[h%56]; } return o; };   // a stand-in for the hmac
const arShort=r=>apSubName(String((r.subject||{}).address||'').split(',')[0]);
function arBuild(r){ const {from,to}=apPastYear(); if(!r.contact_id&&!r.lead_id&&!r.property_id) throw new Error('Start from a lead, a person or a property'); if(arAsk(r)) throw new Error('Say first whether the home is one of your own listings'); if(!r.suburbs.length) throw new Error('Choose a suburb first');
  if(r.choose_by==='price'&&(r.price_low==null||r.price_high==null)) throw new Error('Type your price range first'); if(r.choose_by==='price'&&r.price_low>r.price_high) throw new Error('Put the lower price first');
  if(r.choose_by==='floor'&&!(+r.subject.floor_m2>0)) throw new Error((r.own_listing?'This is one of your own listings, so the sales are chosen by floor area, not by price. ':'')+"Add the home's floor area first"); const short=arShort(r); if(r.choose_by==='floor'&&!short) throw new Error('Add the address of the home they are looking at first');
  const L=arLines(r); if(!L.length) throw new Error('No sales are on record in those suburbs over the past year'); const nt=L.filter(x=>x.ticked).length; if(nt>100) throw new Error('That picks out '+nt+' sales. A report holds up to 100 photo tiles, so choose a narrower range or leave some out');
  const med=a=>{ const s=a.slice().sort((x,y)=>x-y), m=s.length/2; return s.length?Math.round(s.length%2?s[Math.floor(m)]:(s[m-1]+s[m])/2):null; }, U=arUnits(r.suburbs), inU=(u,x)=>u.suburbs.some(y=>arLow(y)===arLow(x.suburb));
  const areas=U.map(u=>{ const z=L.filter(x=>inU(u,x)), h=z.filter(x=>x.kind==='home'), t=h.filter(x=>x.days!=null); return Object.assign({},u,{sold:z.length,homes:h.length,median:h.length>=3?med(h.map(x=>x.price)):null,timed:t.length,days:t.length>=3?med(t.map(x=>x.days)):null,quick:t.length>=3?t.filter(x=>x.days<=21).length:null,
    low:h.length>=3?Math.min(...h.map(x=>x.price)):null,high:h.length>=3?Math.max(...h.map(x=>x.price)):null,sections:z.filter(x=>x.kind==='section').length,acreage:z.filter(x=>['acre','lifestyle','other'].includes(x.kind)).length}); });
  const sp=siteRow(), t=(sp.about||{}).tim||{}, idx=L.map((x,i)=>i), clip=(DB.header_clips||[]).filter(c=>!c.archived_at).sort((x,y)=>((y.id===r.clip_id)-(x.id===r.clip_id))||((!!y.is_default)-(!!x.is_default))||((x.sort_order||0)-(y.sort_order||0)))[0];
  const rv=(DB.tim_reviews||[]).filter(v=>v.ticked&&!v.removed_at&&v.body).sort((x,y)=>((y.id===r.review_id)-(x.id===r.review_id))||(y.rating-x.rating)||(x.reviewed_on<y.reviewed_on?1:-1))[0];
  const subject={}; if(r.subject.address) Object.assign(subject,{address:apSubName(r.subject.address),short}); ['bedrooms','floor_m2','land_m2'].forEach(k=>{ if(r.subject[k]!=null) subject[k]=+r.subject[k]; });
  const content=Object.assign({v:1,kind:r.kind,own_listing:!!r.own_listing,for:r.for_name,made_on:to,from,to,subject,areas,choose_by:r.choose_by,rows:L.map(x=>[x.address,x.suburb,x.sold_on,x.price,x.bedrooms,x.floor_m2,x.land_m2,x.days,x.kind,x.photos.length,x.earlier]),
    picked:idx.filter(i=>L[i].picked),tiles:idx.filter(i=>L[i].ticked).sort((x,y)=>(inU(U[0],L[y])-inU(U[0],L[x]))||x-y),review:rv?{reviewer:rv.reviewer,rating:rv.rating,on:rv.reviewed_on,body:rv.body}:null,
    contact:{name:sp.name,licence:sp.licence,phone:sp.phone,email:sp.email,photo_path:sp.photo_path||null,about:{heading:t.heading||'',body:t.body||'',image_path:t.image_path||null}}},r.choose_by==='price'?{range:{low:r.price_low,high:r.price_high}}:{floor_tol:r.floor_tol},r.kind==='seller'&&sp.booking_url?{booking:sp.booking_url}:{});
  const photos={}; L.forEach((x,i)=>{ if(x.ticked&&x.photos.length) photos[i]=x.photos; }); return {content,media:clip?{path:clip.path,still:clip.still_path||null,credit:clip.credit}:{},photos,sale_ids:L.map(x=>x.id)}; }
function arBrief(r){ const c=arNewest(r), l=LD().find(x=>x.id===r.lead_id), vs=ARV().filter(v=>v.report_id===r.id); return {id:r.id,kind:r.kind,status:r.status,for_name:r.for_name,contact_id:arPerson(r.contact_id),lead_id:r.lead_id,property_id:r.property_id,started_from:r.started_from,address:(r.subject||{}).address||'',suburb:(arUnits(r.suburbs)[0]||{}).name||'',own_listing:r.own_listing,
  sent_at:r.sent_at,sent_how:r.sent_how,created_at:r.created_at,made_at:c&&c.made_at,version:c&&c.version,changed:!!c&&r.changed_at>c.made_at,since:c?arSalesAll(r.suburbs).filter(s=>!c.sale_ids.includes(s.id)).length:null,price_own:r.kind==='buyer'&&r.status!=='off'&&!!c&&c.content.choose_by==='price'&&(adr=>arOwnListing(null,adr)||(adr===apSubName((r.subject||{}).address||'')&&(r.own_listing===true||arOwnListing(r.property_id,(r.subject||{}).address))))((c.content.subject||{}).address||''),visits:vs.length,last_visit:vs.map(v=>v.at).sort().pop()||null,prospective_seller_at:(l&&l.prospective_seller_at)||null}; }
function arState(r0){ const r=arSettled(r0), found=r.kind==='buyer'&&arOwnListing(r.property_id,(r.subject||{}).address), L=arLines(r), l=LD().find(x=>x.id===r.lead_id), c=CT().find(x=>x.id===arPerson(r.contact_id)), ms=c?CM().filter(m=>m.contact_id===c.id&&!m.opted_out_at):[], act=c&&(c.status||'active')==='active', pick=q=>(ms.filter(q).sort((x,y)=>((y.kind==='mobile')-(x.kind==='mobile'))||((!!y.is_primary)-(!!x.is_primary)))[0]||{}).value||null;
  return Object.assign(arBrief(r),{subject:r.subject,own_found:found,ask_own:arAsk(r),looks_like:r.kind==='buyer'&&!found?arLike((r.subject||{}).address):null,copy_by:((arNewest(r)||{}).content||{}).choose_by||null,suburbs:r.suburbs,units:arUnits(r.suburbs),choose_by:r.choose_by,price_low:r.price_low,price_high:r.price_high,floor_tol:r.floor_tol,clip_id:r.clip_id,review_id:r.review_id,left_out:r.left_out,total:L.length,
    lines:L.filter(x=>x.picked).map(x=>({id:x.id,address:x.address,suburb:x.suburb,sold_on:x.sold_on,price:x.price,bedrooms:x.bedrooms,floor_m2:x.floor_m2,land_m2:x.land_m2,kind:x.kind,photos:x.photos.length,first:x.photos[0]||null,earlier:x.earlier,ticked:x.ticked})),booking_url:siteRow().booking_url||'',
    link:r.slug?'https://portal.dunnerstunner.co.nz/area/'+r.slug+'-'+arCode(r):null,copies:ARC().filter(x=>x.report_id===r.id).sort((x,y)=>y.version-x.version).map(x=>({version:x.version,made_at:x.made_at})),visit_list:ARV().filter(v=>v.report_id===r.id).sort((x,y)=>y.visit-x.visit).map(v=>({visit:v.visit,at:v.at,told_at:v.told_at||null})),
    lead:l?{id:l.id,place:l.place,status:l.status,connected_at:l.connected_at||null}:null,person:c?{id:c.id,name:ctName(c),first:c.preferred_name||c.first_name||String(c.display_name||'').split(' ')[0],mobile:act?pick(m=>['mobile','phone'].includes(m.kind)):null,email:act&&c.marketing_consent!=='opted_out'?pick(m=>m.kind==='email'&&m.got!=='found'&&!m.bounced_at):null}:null}); }
function areaRpc(name,a,me){ try{ if(offline()) return netFail(); if(!isAgentMe()) return bad('Agent only'); const get=()=>{ const r=ARR().find(x=>x.id===a.p_id); if(!r) throw new Error('That report is not there'); return r; };
  const mark=lid=>{ const l=LD().find(x=>x.id===lid); if(l) l.prospective_seller_at=ARR().filter(r=>r.lead_id===lid&&r.kind==='seller'&&r.sent_at).map(r=>r.sent_at).sort()[0]||null; };
  if(name==='agent_area_reports') return ok(ARR().filter(r=>(!a.p_lead||r.lead_id===a.p_lead)&&(!a.p_property||r.property_id===a.p_property)&&(!a.p_contact||r.contact_id===a.p_contact||arPerson(r.contact_id)===a.p_contact)).sort((x,y)=>(x.sent_at||x.created_at)<(y.sent_at||y.created_at)?1:-1).map(arBrief));
  if(name==='agent_area_report_get') return ok(arState(get()));
  if(name==='agent_area_suburbs'){ const n={}; arSalesAll().forEach(s=>{ if(s.suburb) n[s.suburb]=(n[s.suburb]||0)+1; }); return ok({groups:arGroups(),suburbs:Object.keys(n).sort().map(k=>({name:k,sold:n[k]}))}); }
  if(name==='agent_area_booking_save'){ const u=String(a.p_url||'').trim(); if(u&&!/^https:\/\/[A-Za-z0-9.-]+\.[A-Za-z]{2,}(\/[^\s"'<>]*)?$/.test(u)) return bad('Paste the whole link, starting with https://'); siteRow().booking_url=u; save(); return ok({booking_url:u}); }
  if(name==='agent_area_report_new'){ const p=a.p||{}, fr=p.from, k0=p.kind||'seller', nope='Start from a lead, a person or a property'; let k=k0, l=null, cid=null, pid=null; if(!p.id||!['lead','person','property'].includes(fr)||!['seller','buyer'].includes(k)) return bad(nope);
    if(fr==='lead'){ l=LD().find(x=>x.id===p.id); if(!l) return bad('Lead not found'); if(l.kind!=='seller') return bad("A buyer's report starts from their page in People"); cid=l.contact_id; pid=l.property_id; k='seller'; }
    else if(fr==='property'){ if(!PT().some(x=>x.id===p.id)) return bad('Property not found'); pid=p.id; k='seller'; l=LD().filter(x=>x.property_id===pid&&x.kind==='seller'&&x.status==='open').sort((x,y)=>x.created_at<y.created_at?1:-1)[0]||null; cid=(l&&l.contact_id)||(CPL().find(x=>x.property_id===pid&&x.role==='owner'&&x.is_current)||{}).contact_id||null; }
    else { if(!CT().some(x=>x.id===p.id)) return bad('Person not found'); cid=arPerson(p.id); if(k==='seller'){ l=LD().filter(x=>x.kind==='seller'&&x.status==='open'&&(x.contact_id===cid||(DB.lead_people||[]).some(y=>y.lead_id===x.id&&y.contact_id===cid))).sort((x,y)=>x.created_at<y.created_at?1:-1)[0]||null; pid=(l&&l.property_id)||(CPL().find(x=>x.contact_id===cid&&x.role==='owner'&&x.is_current)||{}).property_id||null; } }
    cid=arPerson(cid); const lid=l?l.id:null, had=ARR().find(x=>x.status==='draft'&&x.kind===k&&x.lead_id===lid&&x.contact_id===cid&&(k==='buyer'||x.property_id===pid)); if(had) return ok(Object.assign(arState(had),{again:true}));
    const adr=(PT().find(x=>x.id===pid)||{}).address||'', sb=reportAddrSuburb(adr), prev=sb&&ARR().filter(x=>arLow(x.suburbs[0])===arLow(sb)).sort((x,y)=>x.changed_at<y.changed_at?1:-1)[0]; let subs=[]; if(sb) subs=arExpand(prev?prev.suburbs:[sb]); else if(k==='buyer'){ const w=(DB.crm_profiles||[]).find(x=>x.contact_id===cid&&x.profile_type==='buyer'); try{ subs=arExpand(w&&w.suburbs); }catch(_){ subs=[]; } }
    const r={id:uid(),kind:k,contact_id:cid,lead_id:lid,property_id:pid,started_from:fr,for_name:ctName(CT().find(x=>x.id===cid)),subject:Object.assign(adr?{address:adr}:{},pid?arFacts(pid):{}),typed:[],own_listing:k==='seller'?false:null,suburbs:subs,choose_by:'price',price_low:null,price_high:null,floor_tol:20,left_out:[],clip_id:null,review_id:null,status:'draft',slug:null,sent_at:null,sent_how:null,sent_touch:null,sent_prev:null,changed_at:now(),created_at:stamp(),updated_at:now(),created_by:me.email};
    ARR().push(r); save(); return ok(arState(r)); }
  if(name==='agent_area_report_save'){ const o=get(), r=JSON.parse(JSON.stringify(o)), p=a.p||{}; if('at' in p&&!('address' in p)&&['own_listing','bedrooms','floor_m2','land_m2'].some(k=>k in p)&&String(p.at||'')!==String(r.subject.address||'')) return bad('The home was changed on another screen. Check it here, then carry on'); if('for_name' in p) r.for_name=lTxt(p,'for_name',120);
    if('address' in p){ const v=lTxt(p,'address',300); if(r.kind==='seller'&&r.property_id){ if(v!==(r.subject.address||'')) return bad('The address comes from the property'); }
      else if(v!==(r.subject.address||'')){ const k=slPropKey(v), f=r.kind==='buyer'&&k&&PT().find(x=>!x.profile_only&&slPropKey(x.address)===k), was=!!o.subject.address; r.property_id=f?f.id:null; r.gave={}; if(r.kind==='buyer') r.own_listing=null; if(was) r.typed=[]; r.subject=Object.assign({},was?{}:r.subject,v?{address:v}:{},f?arFacts(f.id):{}); if(!v) delete r.subject.address; if(v&&!r.suburbs.length){ const s=reportAddrSuburb(v); if(s) r.suburbs=arExpand([s]); } } }
    for(const [k,mx] of [['bedrooms',30],['floor_m2',5000],['land_m2',90000000]]) if(k in p){ const v=lTxt(p,k,20).replace(/[, ]/g,''); if(!v){ delete r.subject[k]; r.typed=r.typed.filter(x=>x!==k); continue; } if(!/^[0-9]{1,8}(\.[0-9]{1,2})?$/.test(v)) return bad('Use numbers for the bedrooms, floor and land'); if(+v<=0||+v>mx||(k==='bedrooms'&&+v%1)) return bad('Check the bedrooms, floor and land'); if(+r.subject[k]!==+v){ r.subject[k]=+v; r.typed=r.typed.filter(x=>x!==k).concat(k); } }   // nothing on the property until it is made
    if('suburbs' in p) r.suburbs=arExpand(p.suburbs); if('own_listing' in p&&r.kind==='buyer'){ if(!['true','false'].includes(String(p.own_listing))) return bad('Say Yes or No'); if(!r.subject.address) return bad('Add the address of the home they are looking at first'); r.own_listing=String(p.own_listing)==='true'; }
    if('choose_by' in p){ if(!['price','floor'].includes(p.choose_by)) return bad('Choose by price or by floor area'); if(r.kind==='seller'&&p.choose_by!=='price') return bad("A seller's report is chosen by price"); r.choose_by=p.choose_by; }
    for(const k of ['price_low','price_high']) if(k in p){ const v=lTxt(p,k,20).replace(/[$, ]/g,''); if(v&&(!/^[0-9]{1,9}$/.test(v)||+v<1)) return bad('Use whole dollars for the price range'); r[k]=v?+v:null; }
    if('floor_tol' in p){ if(!['10','20','30','40'].includes(String(p.floor_tol))) return bad('Choose 10, 20, 30 or 40%'); r.floor_tol=+p.floor_tol; } Object.assign(r,arSettled(r)); if('left_out' in p) r.left_out=[...new Set(p.left_out)];
    if('clip_id' in p){ r.clip_id=p.clip_id||null; if(r.clip_id&&!(DB.header_clips||[]).some(c=>c.id===r.clip_id&&!c.archived_at)) return bad('That clip is no longer in your library'); } if('review_id' in p){ r.review_id=p.review_id||null; if(r.review_id&&!(DB.tim_reviews||[]).some(v=>v.id===r.review_id&&v.ticked&&!v.removed_at)) return bad('That review is not one you have ticked'); }
    Object.assign(o,r,{changed_at:stamp(),updated_at:now()}); save(); return ok(arState(o)); }
  if(name==='agent_area_report_preview'){ const r=get(), s=arSettled(r), b=arBuild(s); delete b.sale_ids; b.now_own=s.choose_by!==r.choose_by; return ok(b); }
  if(name==='agent_area_report_copy'){ const c=ARC().filter(x=>x.report_id===a.p_id&&(a.p_version==null||x.version===a.p_version)).sort((x,y)=>y.version-x.version)[0]; return ok(c?{version:c.version,made_at:c.made_at,content:c.content,media:c.media,photos:c.photos,sha256:c.sha256,sealed_ok:true}:null); }
  if(name==='agent_area_report_make'){ const r=get(), s=arSettled(r), b=JSON.parse(JSON.stringify(arBuild(s))); Object.assign(r,s);
    if(r.property_id){ const had=arFacts(r.property_id); [['bedrooms','pBed'],['floor_m2','pFloor'],['land_m2','pLand']].forEach(([k,key])=>{ const g=r.gave||(r.gave={}); if((r.typed||[]).includes(k)&&k in r.subject&&(!(k in had)||(k in g&&had[k]===g[k]&&had[k]!==r.subject[k]))){ sharedRpc('agent_profile_set',{p_property:r.property_id,p_key:key,p_value:String(r.subject[k])},me); g[k]=r.subject[k]; } }); r.typed=[]; }
    const was=arNewest(r); ARC().push(Object.assign({id:uid(),report_id:r.id,version:(was?was.version:0)+1,sha256:'0'.repeat(64),made_at:stamp(),made_by:me.email},b)); if(!r.slug){ r.status='ready'; r.slug=((b.content.subject.short||b.content.areas[0].name).toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'').slice(0,60))||'dunedin'; } save(); return ok(arState(r)); }
  if(name==='agent_area_report_sent'){ const r=get(), c=CT().find(x=>x.id===arPerson(r.contact_id)); if(a.p_on!==false){ if(r.status==='draft') return bad('Make the report first'); if(r.status==='off') return bad('The link is off. Turn it on first'); if(r.sent_at) return ok(arState(r)); if(!['text','email','link'].includes(a.p_how)) return bad('Choose how it went');
      const t={id:uid(),channel:{text:'sms',email:'email',link:'other'}[a.p_how],direction:'out',occurred_at:now(),summary:'Sent an area report: '+((arUnits(r.suburbs)[0]||{}).name||'Dunedin')+(arShort(r)?', for '+arShort(r):''),source:'area_report',created_at:now()}; if(c||r.property_id){ CCM().push(t); CCL().push({id:uid(),communication_id:t.id,contact_id:c?c.id:null,property_id:r.property_id,role:'about',matched_by:'manual',lead_id:r.lead_id}); r.sent_touch=t.id; }
      r.sent_prev=c?c.last_contacted_at||null:null; if(c) c.last_contacted_at=t.occurred_at; Object.assign(r,{status:'sent',sent_at:t.occurred_at,sent_how:a.p_how}); }
    else if(r.sent_at){ const was=r.sent_touch&&CCM().find(x=>x.id===r.sent_touch); if(was){ const n={id:uid(),channel:was.channel,direction:was.direction,occurred_at:now(),summary:'Not sent after all.',source:'area_report',corrects:was.id,pre_diary:false,created_at:stamp()}; CCM().push(n); CCL().filter(x=>x.communication_id===was.id).forEach(x=>CCL().push(Object.assign({},x,{id:uid(),communication_id:n.id}))); }   /* 100: never taken away */ if(c&&c.last_contacted_at===r.sent_at) c.last_contacted_at=[r.sent_prev,...ARR().filter(y=>y!==r&&y.sent_at&&arPerson(y.contact_id)===c.id).map(y=>y.sent_at)].filter(Boolean).sort().pop()||null; if(c) ARR().forEach(y=>{ if(y===r||!y.sent_at||arPerson(y.contact_id)!==c.id) return; if(y.sent_prev===r.sent_at) y.sent_prev=r.sent_prev; else if(r.sent_prev&&y.sent_at>r.sent_prev&&(y.sent_prev||'')<r.sent_prev) y.sent_prev=r.sent_prev; }); Object.assign(r,{status:r.status==='sent'?'ready':r.status,sent_at:null,sent_how:null,sent_touch:null,sent_prev:null}); }
    if(r.lead_id&&r.kind==='seller') mark(r.lead_id); save(); return ok(arState(r)); }
  if(name==='agent_area_report_link'){ const r=get(); if(!r.slug) return bad('Make the report first'); r.status=a.p_on===false?'off':r.sent_at?'sent':'ready'; save(); return ok(arState(r)); }
  if(name==='agent_area_report_discard'){ const r=get(); if(r.status!=='draft') return bad('This report has been made, so it is kept. You can turn its link off'); DB.area_reports=ARR().filter(x=>x!==r); save(); return ok({ok:true}); }
  return bad('unknown '+name); }catch(e){ return bad(e.message); } }
function rpcInner(name,a){
  const me=S&&S.user; const ag=a&&a.a?DB.agreements.find(x=>x.id===a.a):null;
  if(TL_RPCS.includes(name)) return tlRpc(name,a||{},me);   // 073: one timeline per property
  if(AR_RPCS.includes(name)) return areaRpc(name,a||{},me);   // 086: area reports
  if(name.startsWith('area_report_')) return bad('permission denied for function '+name);
  const mine=()=>DB.agreement_people.find(p=>p.agreement_id===a.a&&p.user_id===me.id);
  if(['agent_property_profile','agent_profile_choose','agent_profile_tick','agent_profile_set','agent_person_link_resolve','my_property_profile'].includes(name)) return sharedRpc(name,a,me);
  if(name.startsWith('agent_fv_')||name==='agent_tap_extra') return fvRpc(name,a,me);
  if(name.startsWith('agent_council_')) return councilRpc(name,a,me);
  if(name.startsWith('agent_appraisal_template')) return tplRpc(name,a,me);   // 048: appraisal templates
  if(name==='agent_appraisal_create'||name==='agent_appraisal_save'||name==='agent_appraisal_suburb_sales') return appraisalRpc(name,a,me);   // 039: the past year's sales
  if(name==='agent_site_photo') return sitePhotoRpc(a||{});
  if(['site_profile_public','agent_site_profile_save','contact_send','agent_contact_done'].includes(name)) return siteRpc(name,a,me);
  if(['agent_comps_import','agent_comps_order','agent_market_import','agent_report_imported','agent_reviews_import','agent_review_tick','agent_market_sale_leave_out','agent_market_sales_review','agent_market_report_months','agent_header_clip_default','agent_header_clip_archive'].includes(name)) return lw3cRpc(name,a,me);
  if(SL_RPCS.includes(name)) return slRpc(name,a,me);   // 054: the Sales library and the storage watch
  if(FS_RPCS.includes(name)) return fsRpc(name,a,me);   // 067: the For-sale list
  if(DIR_RPCS.includes(name)) return dirRpc(name,a||{},me);   // the directory: lawyers and agents
  if(name==='agent_dwellhub_status') return dhStatusRpc();   // 056: the DwellHub connection
  if(name==='agent_dwellhub_adverts'){ if(offline()) return netFail(); if(!isAgentMe()) return bad('Agent only'); if(typeof a.p_on!=='boolean') return bad('Say on or off'); DHUB().send_adverts=a.p_on; save(); return dhStatusRpc(); }   // 091
  if(AP_RPCS.includes(name)) return apRpc(name,a,me);
  if(SIGN_RPCS.includes(name)) return signRpc(name,a,me);
  if(DRAFT_RPCS.includes(name)) return draftRpc(name,a,me);
  if(name.startsWith('offer_sign_')||name.startsWith('offer_round_')) return bad('permission denied for function '+name);
  if(name.startsWith('agent_offer_')) return offerRpc(name,a,me);
  if(name.startsWith('offer_public_')||name==='campaign_calendar_read') return bad('permission denied for function '+name);
  const V=()=>(DB.agreement_variations||=[]), VS=()=>(DB.variation_signatures||=[]);
  const vafter=(vr)=>{ const rem=DB.agreement_people.filter(p=>p.agreement_id===vr.agreement_id&&p.legal_name&&p.signed_at&&!VS().some(s=>s.variation_id===vr.id&&s.person_id===p.id)).length; if(!rem){vr.status='signed';vr.signed_at=now();} save(); return ok({remaining:rem}); };
  if(name==='agent_new_variation'){ if(!['signed','countersigned'].includes(ag.status)) return bad('Only a signed agreement can be varied or extended'); if(V().some(v=>v.agreement_id===a.a&&['draft','sent'].includes(v.status))) return bad('Finish or withdraw the open variation first'); const n=V().filter(v=>v.agreement_id===a.a).reduce((m,v)=>Math.max(m,v.number),0)+1; const r={id:uid(),agreement_id:a.a,number:n,status:'draft',changes:{},summary:[],created_at:now()}; V().push(r); save(); return ok(r.id); }
  if(name==='agent_issue_variation'){ const vr=V().find(v=>v.id===a.v); if(vr.status!=='draft') return bad('issued'); if(!vr.summary.length) return bad('Choose at least one change'); VS().push({id:uid(),variation_id:vr.id,agreement_id:vr.agreement_id,person_id:null,signer_role:'agent',signer_name:'Timothy McGuire',snapshot:a.p_snapshot,signed_at:now()}); vr.status='sent'; vr.sent_at=now(); vr.signing_mode=a.p_mode; save(); return ok(null); }
  if(name==='vendor_sign_variation'){ const vr=V().find(v=>v.id===a.v); const m=DB.agreement_people.find(p=>p.agreement_id===vr.agreement_id&&p.user_id===me.id); if(vr.status!=='sent') return bad('not open'); if(VS().some(s=>s.variation_id===vr.id&&s.person_id===m.id)) return bad('Already signed'); { const e_=ownEmailErr(vr.agreement_id,m); if(e_) return bad(e_); } VS().push({id:uid(),variation_id:vr.id,agreement_id:vr.agreement_id,person_id:m.id,signer_role:'client',signer_name:m.legal_name,snapshot:a.p_snapshot,signed_at:now()}); return vafter(vr); }
  if(name==='agent_sign_variation_in_person'){ const vr=V().find(v=>v.id===a.v); const pr=DB.agreement_people.find(p=>p.id===a.pid); if(vr.status!=='sent') return bad('not open'); { const e_=idCheckErr(a.p_snapshot,pr.legal_name,pr.id); if(e_) return bad(e_); } VS().push({id:uid(),variation_id:vr.id,agreement_id:vr.agreement_id,person_id:pr.id,signer_role:'client',signer_name:pr.legal_name,snapshot:a.p_snapshot,signed_at:now()}); return vafter(vr); }
  if(name==='agent_withdraw_variation'){ const vr=V().find(v=>v.id===a.v); if(vr.status==='draft') DB.agreement_variations=V().filter(v=>v!==vr); else {vr.status='withdrawn';vr.withdrawn_at=now();} save(); return ok(null); }
  const PLS=()=>(DB.prelistings||=[]);
  if(name.startsWith('pl_')){ const r=PLS().find(x=>x.id===a.p); if(!r||r.contact_email!==me.email) return bad('Not found');
    if(name==='pl_save'){ if(r.status!=='appraisal') return bad('sent'); Object.assign(r.answers,a.patch); r.proceeded_at=r.proceeded_at||now(); save(); return ok(null); }
    if(name==='pl_submit'){ if(r.status!=='appraisal') return bad('sent'); const os=(a.patch.owners||[]); if(!os.length||os.some(o=>!o.name||!o.email)) return bad("Add each owner's full name and email"); Object.assign(r.answers,a.patch); r.status='submitted'; r.submitted_at=now(); if(r.property_id){ const ids=(r.answers.owners||[]).map(o=>mergePerson(r.property_id,o.name,o.pref,o.email,o.mobile,null,'questionnaire')).filter(Boolean); if(ids.length) PP().forEach(x=>{ if(x.property_id===r.property_id&&x.role==='owner'&&x.source==='appraisal'&&!ids.includes(x.id)) x.role='contact'; }); syncPrelisting(r); } save(); return ok(null); }
    if(name==='pl_question'){ if(!['plan','question'].includes(r.status)) return bad('no plan'); r.status='question'; r.question=a.q; r.question_at=now(); save(); return ok(null); }
    if(name==='pl_accept'){ if(r.status!=='plan') return bad('tick first'); const aid=uid(); const pr=PT().find(x=>x.id===r.property_id)||{description:{},disclosures:{},ownership:{}}; DB.agreements.push({id:aid,ref:'MRE-2026-'+(1001+DB.agreements.length),address:pr.address||r.address,property_id:r.property_id,status:'draft',config:{appr:'done',ask:'875000',askBasis:'median',flat:'',thr:'250000',pct:'',aml:'Manual',approach:'invited',method:r.appraisal.method,prelisting_id:r.id,title:pr.title_ref||'',owners:pr.owners_on_title||''},answers:Object.assign({},pr.description,pr.disclosures,pr.ownership,{_from_prelisting:true}),legal:{},agreement_version:'v3.15-26102026',created_at:now(),updated_at:now()}); PP().filter(x=>x.property_id===r.property_id&&(x.role||'owner')==='owner'&&(x.legal_name||x.email)).sort((a,b)=>a.position-b.position).forEach((o,i)=>DB.agreement_people.push({id:uid(),agreement_id:aid,position:i+1,legal_name:o.legal_name,pref_name:o.pref_name||'',email:o.email,phone:o.phone||''})); syncAgreement(DB.agreements.at(-1)); r.status='accepted'; r.accepted_at=now(); r.agreement_id=aid; save(); return ok(aid); }
    if(name==='pl_signing_ready'){ const g=DB.agreements.find(x=>x.id===r.agreement_id); return ok(!!g&&g.status!=='draft'); }
  }
  // documents after signing (migrations/005): forms, their signatures, and the REA guide receipt
  const PF=()=>(DB.property_forms||=[]), FS=()=>(DB.form_signatures||=[]), GR=()=>(DB.guide_receipts||=[]);
  const isParty=aid=>!!me&&DB.agreement_people.some(p=>p.agreement_id===aid&&p.user_id===me.id);
  const FV={vendor_declaration:'VD-2026-11',healthy_homes:'HH-2026-11'};
  const fsha=o=>{ let h=0; const t=JSON.stringify(o); for(let i=0;i<t.length;i++) h=(h*31+t.charCodeAt(i))>>>0; return h.toString(16).padStart(8,'0').repeat(8); };
  const fAfter=fm=>{ const rem=DB.agreement_people.filter(p=>p.agreement_id===fm.agreement_id&&p.legal_name&&p.signed_at&&!FS().some(s=>s.form_id===fm.id&&s.person_id===p.id)).length; if(!rem){ fm.status='signed'; fm.signed_at=now(); DB.agreement_events.push({id:uid(),agreement_id:fm.agreement_id,at:now(),actor:'system',kind:'form_all_signed',detail:{form:fm.kind}}); } save(); return ok({remaining:rem}); };
  const fCheck=(fm,signer,path)=>{ const g=DB.agreements.find(x=>x.id===fm.agreement_id); if(!g||!['signed','countersigned'].includes(g.status)) return 'The agreement for this document is no longer in force'; const pre='agreements/'+fm.agreement_id+'/signatures/'; if(!String(path||'').startsWith(pre)||!String(path).slice(pre.length).includes('form-'+fm.id+'-'+signer+'-')) return 'Bad signature path'; return ''; };
  const fSign=(fm,pr,a,extra)=>{ if(needsChecks(fm)) return bad('Please check each answer Tim noted at the inspection before signing'); if(needsAnswers(fm)) return bad('Please answer each question Tim noted at the inspection before signing'); const snap=Object.assign({},a.p_snapshot,{form_kind:fm.kind,form_version:fm.form_version,form_data:fm.data,agent_data:fm.agent_data},extra||{}); FS().push({id:uid(),form_id:fm.id,agreement_id:fm.agreement_id,person_id:pr.id,signer_role:'client',signer_name:pr.legal_name,image_path:a.p_image_path,snapshot:JSON.parse(JSON.stringify(snap)),snapshot_sha256:fsha(snap),user_agent:a.p_user_agent,signed_at:now()}); DB.agreement_events.push({id:uid(),agreement_id:fm.agreement_id,at:now(),actor:me.email,kind:'form_signed',detail:{form:fm.kind,name:pr.legal_name}}); return fAfter(fm); };
  if(name==='vendor_form_start'){ if(!isParty(a.a)) return bad('Not your agreement'); const g=DB.agreements.find(x=>x.id===a.a); if(!['signed','countersigned'].includes(g.status)) return bad('This comes after the agreement is signed'); if(!FV[a.p_kind]) return bad('Unknown document'); let fm=PF().find(x=>x.agreement_id===a.a&&x.kind===a.p_kind); if(!fm){ fm={id:uid(),property_id:g.property_id,agreement_id:a.a,kind:a.p_kind,form_version:FV[a.p_kind],status:'draft',data:a.p_kind==='vendor_declaration'?inspPrefill(g.property_id,{}):{},agent_data:{},created_by:me.email,created_at:now(),updated_at:now(),document_id:null}; PF().push(fm); DB.agreement_events.push({id:uid(),agreement_id:a.a,at:now(),actor:me.email,kind:'form_started',detail:{form:a.p_kind}}); save(); } return ok(fm.id); }
  if(name==='vendor_form_save'){ const fm=PF().find(x=>x.id===a.f); if(!fm||!isParty(fm.agreement_id)) return bad('Not found'); if(fm.kind!=='vendor_declaration') return bad('Tim fills in this one'); if(fm.status!=='draft') return bad('This document can no longer be changed');
    const P=JSON.parse(JSON.stringify(a.patch||{})); if(!isObj(P)) return bad('Too much to save at once'); try{ localStorage.setItem('lastVendorSave', JSON.stringify(P)); }catch(_){} /* for tests: what the page sent */ const m=DB.agreement_people.filter(p=>p.agreement_id===fm.agreement_id&&p.user_id===me.id).sort((x,y)=>x.position-y.position)[0]; if(!m) return bad('Not found');
    const d=JSON.parse(JSON.stringify(fm.data||{})), ans=isObj(d.answers)?d.answers:{}, pre=isObj(d.pre)?d.pre:{}, chk=isObj(d.checked)?d.checked:{}, nt=isObj(d.noted)?d.noted:{};
    // any change to one of Tim's notes: the person changing it, and whether it now differs from his note (by value)
    const mine=(k,val)=>({by:m.id,name:m.legal_name,at:now(),changed:(k in nt)&&!declSame(nt[k],val)});
    if(isObj(P.answers)) for(const [k,v] of Object.entries(P.answers)){ if(!isObj(v)) return bad('Not an answer'); if(pre[k]==='inspection'&&!declSame(ans[k],v)){ if(!hasAnswer(k,v)) return bad(NEED_ANSWER); chk[k]=mine(k,v); } ans[k]=v; }
    const ten='tenanted' in P?P.tenanted:d.tenanted;
    if('tenanted' in P&&pre.tenanted==='inspection'&&!declSame(d.tenanted,P.tenanted)){ if(!hasAnswer('tenanted',ten)) return bad(NEED_ANSWER); chk.tenanted=mine('tenanted',ten); }
    if(isObj(P.checked)) for(const [k,v] of Object.entries(P.checked)){ if(pre[k]!=='inspection') continue; if(v===true){ if(!confirmed(chk,k)){ if(!hasAnswer(k,k==='tenanted'?ten:ans[k])) return bad(NEED_ANSWER); chk[k]=mine(k,k==='tenanted'?ten:ans[k]); } } else if(v===false) delete chk[k]; }
    ['tenanted','facts','fileOk','fileChanges','notes','hh','_step','complete','fromFile'].forEach(k=>{ if(k in P) d[k]=P[k]; }); d.answers=ans; d.checked=chk;
    try{ guard('property_forms',fm,{data:d}); }catch(e){ return bad(e.message); } fm.data=d; fm.updated_at=now(); save(); return ok(null); }
  if(name==='vendor_form_sign'){ { const f0=PF().find(x=>x.id===a.f), m0=f0&&DB.agreement_people.find(p=>p.agreement_id===f0.agreement_id&&p.user_id===me.id); if(m0){ const e_=ownEmailErr(f0.agreement_id,m0); if(e_) return bad(e_); } } const fm=PF().find(x=>x.id===a.f); if(!fm||!isParty(fm.agreement_id)) return bad('Not found'); if(fm.status==='signed') return bad('Already signed by everyone'); if(fm.kind==='healthy_homes'&&fm.status!=='ready') return bad("Tim hasn't finished the checklist yet"); const m=DB.agreement_people.find(p=>p.agreement_id===fm.agreement_id&&p.user_id===me.id&&p.signed_at); if(!m) return bad('Signer not found'); if(FS().some(s=>s.form_id===fm.id&&s.person_id===m.id)) return bad('Already signed'); const ce=fCheck(fm,m.id,a.p_image_path); if(ce) return bad(ce); return fSign(fm,m,a); }
  if(name==='agent_form_sign_in_person'){ if(!AGENTS.includes(me.email)) return bad('Not allowed'); { const p0=DB.agreement_people.find(p=>p.id===a.pid); if(p0){ const e_=idCheckErr(a.p_snapshot,p0.legal_name,p0.id); if(e_) return bad(e_); } } const fm=PF().find(x=>x.id===a.f); if(!fm) return bad('Not found'); if(fm.status==='signed') return bad('Already signed by everyone'); if(fm.kind==='healthy_homes'&&fm.status!=='ready') return bad('Finish the checklist first'); const pr=DB.agreement_people.find(p=>p.id===a.pid&&p.agreement_id===fm.agreement_id&&p.signed_at); if(!pr) return bad('Signer not found'); if(FS().some(s=>s.form_id===fm.id&&s.person_id===pr.id)) return bad('Already signed'); const ce=fCheck(fm,pr.id,a.p_image_path); if(ce) return bad(ce); return fSign(fm,pr,a,{signing_method:"In person, on the licensee's device",witnessed_by:'Timothy McGuire'}); }
  if(name==='agent_form_countersign'){ if(!AGENTS.includes(me.email)) return bad('Not allowed'); const fm=PF().find(x=>x.id===a.f); if(!fm) return bad('Not found'); if(fm.kind!=='vendor_declaration') return bad('Only the Vendor Declaration is countersigned'); if(fm.status!=='signed') return bad('Every vendor signs first'); if(fm.countersigned_at) return bad('Already countersigned'); const ce=fCheck(fm,'agent',a.p_image_path); if(ce) return bad(ce); const snap=Object.assign({},a.p_snapshot,{form_kind:fm.kind,form_version:fm.form_version,form_data:fm.data,agent_data:fm.agent_data,countersigned_by:'Timothy McGuire REA#20117983, for McGuire Real Estate Limited',vendor_signatures:FS().filter(s=>s.form_id===fm.id&&s.signer_role==='client').map(s=>s.snapshot_sha256)}); FS().push({id:uid(),form_id:fm.id,agreement_id:fm.agreement_id,person_id:null,signer_role:'agent',signer_name:'Timothy McGuire',image_path:a.p_image_path,snapshot:JSON.parse(JSON.stringify(snap)),snapshot_sha256:fsha(snap),user_agent:a.p_user_agent,signed_at:now()}); fm.countersigned_at=now(); DB.agreement_events.push({id:uid(),agreement_id:fm.agreement_id,at:now(),actor:me.email,kind:'form_countersigned',detail:{form:fm.kind}}); save(); return ok(null); }
  if(name==='vendor_guide_receipt'){ if(!isParty(a.a)) return bad('Not your agreement'); const g=DB.agreements.find(x=>x.id===a.a); if(!['signed','countersigned'].includes(g.status)) return bad('This comes after the agreement is signed'); if(!String(a.p_version||'').trim()) return bad('Guide version missing'); if(!/^[A-Za-z0-9._-]+\.pdf$/.test(a.p_file||'')) return bad('Not a guide file'); if(a.p_sha256!=null&&!/^[0-9a-f]{64}$/.test(a.p_sha256)) return bad('Not a guide fingerprint'); const m=DB.agreement_people.find(p=>p.agreement_id===a.a&&p.user_id===me.id); let r=GR().find(x=>x.person_id===m.id&&x.guide===a.p_guide&&x.version===a.p_version); if(!r){ r={id:GR().length+1,agreement_id:a.a,person_id:m.id,guide:a.p_guide,version:a.p_version,file:a.p_file,sha256:a.p_sha256||null,received_at:now(),user_agent:a.p_user_agent}; GR().push(r); DB.agreement_events.push({id:uid(),agreement_id:a.a,at:now(),actor:me.email,kind:'guide_received',detail:{guide:a.p_guide,version:a.p_version}}); save(); } return ok(r.id); }
  // translation (migration 008)
  const trProblem=(source,text)=>{ const t=String(text==null?'':text).trim(), PH=/\{[A-Za-z][A-Za-z0-9_]*\}/g, TG=/<br\/>|<\/?\d+>/g, NM=/\$?\d+(?:[,.:/]\d+)*%?/g; if(!t) return 'empty'; if(/[\u2014\u2013]/.test(t)) return 'dash'; const bag=(s,re)=>(s.match(re)||[]).slice().sort().join('|'); if(bag(source,PH)!==bag(t,PH)) return 'placeholders changed'; if(bag(source,TG)!==bag(t,TG)) return 'tags changed'; const st=s=>s.replace(PH,' ').replace(TG,' '); if(bag(st(source),NM)!==bag(st(t),NM)) return 'number changed'; for(const k of ['McGuire Real Estate','Timothy McGuire','Tim McGuire','McGuire','Tim','List Now','NZRET','Public Trust','LIM','GST','REA','AML/CFT','Real Estate Authority','Real Estate Agents Act']){ const re=new RegExp('(^|[^A-Za-z])'+k.replace(/[.*+?^${}()|[\]\\/]/g,'\\$&')+'($|[^A-Za-z])'); if(re.test(source)&&!re.test(t)) return 'name changed: '+k; } return ''; };
  const TS=()=>(DB.translation_sets||=[]), pulledSet=(sc,ref,lang)=>TS().some(x=>x.withdrawn&&sameSet(x,sc,ref,lang)), TR=()=>(DB.translations||=[]), UL=()=>(DB.user_language||=[]), TL=()=>(DB.translation_log||=[]);
  const sameSet=(x,sc,ref,lang)=>x.scope===sc&&x.lang===lang&&(x.ref||ZERO)===(ref||ZERO);
  if(name==='get_translations'){ const o={}; TR().filter(x=>x.lang===a.p_lang&&x.scope===a.p_scope&&(x.ref||ZERO)===(a.p_ref||ZERO)&&trVisible(x)).forEach(x=>{ o[x.source]=x.text; }); return ok(o); }
  if(name==='set_my_language'){ if(!me) return bad('Not signed in'); if(!['en','mi','sm','to','hi','ko','zh'].includes(a.p_lang)) return bad('Unknown language'); const r=UL().find(x=>x.user_id===me.id); if(r){ r.lang=a.p_lang; r.updated_at=now(); } else UL().push({user_id:me.id,lang:a.p_lang,updated_at:now()}); save(); return ok(null); }
  if(name.startsWith('agent_')&&['agent_save_translations','agent_store_translations','agent_publish_translations','agent_translation_usage','agent_edit_translation','agent_approve_translations','agent_withdraw_translations'].includes(name)){
    if(!me||!AGENTS.includes(me.email)) return bad('Not allowed');
    if(name==='agent_store_translations'||name==='agent_save_translations'){ if(!['screens','guide','plan','variation'].includes(a.p_scope)||!['mi','sm','to','hi','ko','zh'].includes(a.p_lang)) return bad('Unknown set'); if((a.p_scope==='plan'||a.p_scope==='variation')!==!!a.p_ref) return bad('A plan or variation needs its id'); let n=0, held=0, skipped=0; const problems=[]; const pulled=pulledSet(a.p_scope,a.p_ref,a.p_lang), stt=pulled?'awaiting_check':'approved', who=pulled?null:'Automatic (not checked by a person)';
      (a.p_rows||[]).forEach(r=>{ if(!String(r.source||'').trim()||!String(r.text||'').trim()){ skipped++; return; } const why=trProblem(r.source,r.text); if(why){ skipped++; problems.push({source:String(r.source),reason:why}); return; } let x=TR().find(t=>sameSet(t,a.p_scope,a.p_ref,a.p_lang)&&t.source===r.source); if(!x){ x={id:uid(),scope:a.p_scope,ref:a.p_ref||null,lang:a.p_lang,source:r.source,text:r.text,status:stt,model:a.p_model,translated_at:now(),created_at:now(),approved_by:who,approved_at:pulled?null:now()}; TR().push(x); if(pulled) held++; else n++; } else if(!x.edited_by){ x.text=r.text; x.status=stt; x.approved_by=who; x.approved_at=pulled?null:now(); x.model=a.p_model; x.translated_at=now(); if(pulled) held++; else n++; } });
      if(n) TL().push({id:TL().length+1,at:now(),kind:'approved',scope:a.p_scope,ref:a.p_ref||null,lang:a.p_lang,by_name:'Automatic (not checked by a person)',by_email:me.email,strings:n}); save(); return ok(name==='agent_save_translations'?n:{saved:n,held,skipped,problems}); }
    if(name==='agent_publish_translations'){ let n=0; { const t=TS().find(x=>sameSet(x,a.p_scope,a.p_ref,a.p_lang)); if(t) t.withdrawn=false; else TS().push({scope:a.p_scope,ref:a.p_ref||null,lang:a.p_lang,withdrawn:false}); } TR().filter(x=>sameSet(x,a.p_scope,a.p_ref,a.p_lang)&&x.status==='awaiting_check'&&!trProblem(x.source,x.text)).forEach(x=>{ x.status='approved'; x.approved_by=x.approved_by||'Automatic (not checked by a person)'; x.approved_at=now(); n++; }); if(n) TL().push({id:TL().length+1,at:now(),kind:'approved',scope:a.p_scope,ref:a.p_ref||null,lang:a.p_lang,by_name:'Automatic (not checked by a person)',by_email:me.email,strings:n}); save(); return ok(n); }
    if(name==='agent_translation_usage'){ const c=JSON.parse(localStorage.getItem('trReqs')||'[]').length; return ok({calls:c,failed:0,input_tokens:c*1000,output_tokens:c*500,by_model:{}}); }
    if(name==='agent_edit_translation'){ const x=TR().find(t=>t.id===a.p_id); if(!x) return bad('Not found'); if(x.text===a.p_text) return ok(null); const why=trProblem(x.source,a.p_text); if(why) return bad('That correction cannot be saved ('+why+')'); x.text=a.p_text; x.status=pulledSet(x.scope,x.ref,x.lang)?'awaiting_check':'approved'; x.approved_by=x.approved_by||'Automatic (not checked by a person)'; x.approved_at=x.approved_at||now(); x.edited_by=(a.p_by||'').trim()||'Unnamed'; x.edited_at=now(); TL().push({id:TL().length+1,at:now(),kind:'edited',scope:x.scope,ref:x.ref||null,lang:x.lang,by_name:x.edited_by,by_email:me.email,strings:1,translation_id:x.id}); save(); return ok(null); }
    if(name==='agent_approve_translations'){ return bad('permission denied for function agent_approve_translations'); if(!String(a.p_name||'').trim()) return bad('Type the name of the person who checked it'); if(!Array.isArray(a.p_items)||!a.p_items.length) return bad('Nothing was shown to approve'); let n=0; a.p_items.forEach(it=>{ const x=TR().find(t=>t.id===it.id&&sameSet(t,a.p_scope,a.p_ref,a.p_lang)&&t.status==='awaiting_check'&&t.text===it.text); if(x){ x.status='approved'; x.approved_by=a.p_name.trim(); x.approved_at=now(); n++; } }); if(!n) return bad('Nothing is waiting to be checked, or it changed after you read it'); TL().push({id:TL().length+1,at:now(),kind:'approved',scope:a.p_scope,ref:a.p_ref||null,lang:a.p_lang,by_name:a.p_name.trim(),by_email:me.email,strings:n}); save(); return ok(n); }
    if(name==='agent_withdraw_translations'){ { const t=TS().find(x=>sameSet(x,a.p_scope,a.p_ref,a.p_lang)); if(t) t.withdrawn=true; else TS().push({scope:a.p_scope,ref:a.p_ref||null,lang:a.p_lang,withdrawn:true}); } const rows=TR().filter(x=>sameSet(x,a.p_scope,a.p_ref,a.p_lang)&&x.status==='approved'); rows.forEach(x=>{ x.status='awaiting_check'; }); TL().push({id:TL().length+1,at:now(),kind:'withdrawn',scope:a.p_scope,ref:a.p_ref||null,lang:a.p_lang,by_email:me.email,strings:rows.length}); save(); return ok(rows.length); }
  }
  // agent_set_stage (migration 009): the same rules as the database function
  if(name==='agent_set_stage'){ if(!me||!AGENTS.includes(me.email)) return bad('Agent only'); if(a.p_confirmed!==true) return bad('Please confirm the change first');
    if(!['live','under_offer','sold','settled','withdrawn'].includes(a.p_stage)) return bad('That is not a stage you can set here');
    const p=PT().find(x=>x.id===a.pid); if(!p) return bad('Property not found'); if(['settled','withdrawn'].includes(p.stage)) return bad('This property has finished. Start it again from an appraisal first');
    const RK=['signed','live','under_offer','sold']; if(!RK.includes(p.stage)) return bad('The agreement has to be signed and countersigned first'); if(p.stage===a.p_stage) return bad('It is already at that stage');
    const lv=(DB.agreements||[]).filter(g=>g.property_id===p.id&&live(g)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?-1:1); if(!lv.length) return bad('There is no agreement in force on this property'); const govs=lv.filter(g=>g.status==='countersigned'); if(!govs.length) return bad('Countersign the agreement first');
    const why=String(a.p_reason||'').trim()||null, newest=govs[govs.length-1], from=p.stage; let back=false;   // the governing agreement: the newest in force that is countersigned
    if(['live','under_offer','sold'].includes(a.p_stage)){ if(RK.indexOf(a.p_stage)<RK.indexOf(from)){ back=true; if(!why||why.length<3) return bad('Say why you are going back'); } else if(from==='signed'&&a.p_stage!=='live') return bad('Put it on the market first'); p.stage=a.p_stage; p.stage_at=now(); }
    else { if(a.p_stage==='settled'&&from!=='sold') return bad('Mark it sold before it is settled'); const reason=a.p_stage==='settled'?'Sold and settled':'Withdrawn';
      lv.forEach(g=>{ g.status='ended'; g.ended_at=g.ended_at||now(); DB.agreement_events.push({id:uid(),agreement_id:g.id,at:now(),actor:me.email,kind:'agency_ended',detail:{reason}}); }); p.stage=a.p_stage; p.stage_at=now(); }
    const kind=back?'stage_back':'stage_changed', detail=Object.assign({from,to:a.p_stage},why?{reason:why}:{});
    (DB.property_events||=[]).push({id:DB.property_events.length+1,property_id:p.id,agreement_id:newest.id,at:now(),actor:me.email,kind,detail});
    DB.agreement_events.push({id:uid(),agreement_id:newest.id,at:now(),actor:me.email,kind,detail}); save(); return ok({from,to:a.p_stage,agreement_id:newest.id}); }
  if(name.startsWith('agent_inspection_')){ if(offline()) return bad('Failed to fetch');
    // test switches: mockAuthFail = '1' (the sign-in has run out), mockRefuse = 'd:pegs' (the server names one answer it refuses) or 'all' (a refusal naming none)
    try{ if(localStorage.getItem('mockAuthFail')==='1') return bad('JWT expired'); }catch(_){}
    if(!me||!AGENTS.includes(me.email)) return bad('Agent only');
    if(name==='agent_inspection_start'){ let pid=a.p_property; const addr=String(a.p_address||'').replace(/\s+/g,' ').trim(); let made=false;
      if(!pid){ if(addr.length<3) return bad('Add the address'); if(PT().some(p=>(p.address||'').replace(/\s+/g,' ').trim().toLowerCase()===addr.toLowerCase())) return bad('That address is already on file. Choose it from the list'); pid=newProp(addr).id; made=true; }
      else if(!PT().some(p=>p.id===pid)) return bad('Property not found');
      const p=PT().find(x=>x.id===pid); const open=PI().filter(i=>i.property_id===pid&&i.status==='in_progress'&&(!p.cycle_at||i.started_at>=p.cycle_at)).sort((x,y)=>x.started_at<y.started_at?1:-1)[0];
      if(open){ save(); return ok({inspection_id:open.id,property_id:pid,created_property:made,resumed:true}); }
      const i={id:uid(),property_id:pid,status:'in_progress',facts:{},declaration:{},notes:{},photos:[],stamps:{},applied:{},conflicts:{},resolved:{},sent_form_id:null,sent_at:null,created_by:me.email,started_at:now(),finished_at:null,created_at:now(),updated_at:now()}; PI().push(i); save();
      return ok({inspection_id:i.id,property_id:pid,created_property:made,resumed:false}); }
    const i=PI().find(x=>x.id===a.iid); if(!i) return bad('Inspection not found');
    if(name==='agent_inspection_save'){ const isO=x=>x==null||isObj(x); if(!isO(a.p_facts)||!isO(a.p_decl)||!isO(a.p_notes)||!isO(a.p_stamps)) return bad('Bad answers');
      // the server's limit on one save (60000 characters of answers); mockMaxBatch = n lowers it, for testing how the phone splits a queue
      const size=JSON.stringify(a.p_facts||{}).length+JSON.stringify(a.p_decl||{}).length+JSON.stringify(a.p_notes||{}).length; let lim=60000; try{ lim=+localStorage.getItem('mockMaxBatch')||60000; }catch(_){}
      if(size>lim){ try{ const l=JSON.parse(localStorage.getItem('mockBatchLog')||'[]'); l.push('refused:'+size); localStorage.setItem('mockBatchLog',JSON.stringify(l)); }catch(_){} return bad('Too much to save at once'); }
      try{ const l=JSON.parse(localStorage.getItem('mockBatchLog')||'[]'); l.push('saved:'+size); localStorage.setItem('mockBatchLog',JSON.stringify(l)); }catch(_){}
      let refuse=null; try{ refuse=localStorage.getItem('mockRefuse'); }catch(_){}
      if(refuse==='all') return bad('Something went wrong on the server');
      const W=JSON.parse(JSON.stringify(i)); W.stamps||={}; const ST=a.p_stamps||{}, skipped={}, nowIso=()=>new Date().toISOString();
      const older=sk=>{ const t=stampTs(ST[sk]), o=stampTs(W.stamps[sk]); return t!=null&&o!=null&&o>t; };
      const named=sk=>refuse===sk;   // the server refuses this one answer, by name
      for(const [k,v] of Object.entries(a.p_notes||{})){ const sk='n:'+k; if(!NOTE_KEYS.includes(k)) return bad('Not saved ('+sk+'): unknown section'); if(older(sk)){ skipped[sk]=W.notes[k]??null; continue; } W.stamps[sk]=ST[sk]||nowIso(); if(jblank(v)) delete W.notes[k]; else if(typeof v!=='string'||v.length>4000||named(sk)) return bad('Not saved ('+sk+'): a note can be up to 4000 characters'); else W.notes[k]=v; }
      for(const [k,v] of Object.entries(a.p_decl||{})){ const sk='d:'+k; if(!DECL_KEYS.includes(k)) return bad('Not saved ('+sk+'): unknown question'); if(older(sk)){ skipped[sk]=W.declaration[k]??null; continue; }
        if(jblank(v)||(isObj(v)&&jblank(v.a)&&jblank(v.d))){ delete W.declaration[k]; W.stamps[sk]=ST[sk]||nowIso(); continue; } if(!isObj(v)) return bad('Not saved ('+sk+'): not an answer');
        if(named(sk)) return bad('Not saved ('+sk+'): not one of the choices');
        if(k==='tenanted'){ if(!['now','will','no'].includes(v.a)) return bad('Not saved ('+sk+'): not one of the choices'); W.declaration[k]={a:v.a}; }
        else { if(!jblank(v.a)&&!['yes','no','unknown'].includes(v.a)) return bad('Not saved ('+sk+'): not one of the choices'); if(String(v.d||'').length>4000) return bad('Not saved ('+sk+'): details can be up to 4000 characters'); W.declaration[k]=Object.assign(v.a?{a:v.a}:{},{d:v.d||''}); }
        W.stamps[sk]=ST[sk]||nowIso(); }
      const pr=PT().find(x=>x.id===i.property_id); const ag=(DB.agreements||[]).filter(g=>g.property_id===i.property_id&&live(g)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?1:-1)[0];
      const draftOk=!!ag&&ag.status==='draft'&&!DB.agreement_people.some(p=>p.agreement_id===ag.id&&p.signed_at), draft={};
      const dsc=Object.assign({},pr.description), dis=Object.assign({},pr.disclosures);
      for(const [k,v] of Object.entries(a.p_facts||{})){ const sk='f:'+k; if(!DESC.includes(k)&&!DISC.includes(k)) return bad('Not saved ('+sk+'): unknown property detail');
        if(named(sk)||(!jblank(v)&&!(typeof v==='string'&&v.length<=4000)&&!(Array.isArray(v)&&v.length<=40&&v.every(e=>typeof e==='string')))) return bad('Not saved ('+sk+'): not a property detail');
        if(older(sk)){ skipped[sk]=W.facts[k]??null; continue; } W.stamps[sk]=ST[sk]||nowIso();
        const T=DESC.includes(k)?dsc:dis;
        if(jblank(v)){ if(k in W.applied&&same(T[k],W.applied[k].v)){ const was=W.applied[k].was; if(jblank(was)) delete T[k]; else T[k]=was; }
          // 014: "no hazards" while the agreement in force lists some is a difference for Tim, not a silent clear
          if(['hazards','hazOther'].includes(k)&&ag&&!jblank((ag.answers||{})[k])){ W.facts[k]=v; delete W.applied[k]; delete W.resolved[k]; W.conflicts[k]={agreement_id:ag.id,ref:ag.ref,agreement:ag.answers[k],inspection:v}; continue; }
          delete W.facts[k]; delete W.conflicts[k]; delete W.applied[k]; delete W.resolved[k]; continue; }
        W.facts[k]=v; delete W.resolved[k];
        if(ag&&!jblank((ag.answers||{})[k])&&!same(ag.answers[k],v)){ W.conflicts[k]={agreement_id:ag.id,ref:ag.ref,agreement:ag.answers[k],inspection:v}; continue; }
        delete W.conflicts[k]; W.applied[k]={v,was:k in W.applied?W.applied[k].was:(T[k]??null)}; T[k]=v;
        if(draftOk&&!same((ag.answers||{})[k],v)) draft[k]=v; }
      pr.description=dsc; pr.disclosures=dis; Object.assign(i,W,{updated_at:now()});
      if(Object.keys(draft).length){ const old=JSON.parse(JSON.stringify(ag)); ag.answers=Object.assign({},ag.answers,draft); syncAgreement(ag,old); DB.agreement_events.push({id:uid(),agreement_id:ag.id,at:now(),actor:me.email,kind:'inspection_applied',detail:{keys:Object.keys(draft)}}); }
      save(); return ok({conflicts:i.conflicts,resolved:i.resolved,skipped}); }
    if(name==='agent_inspection_resolve'){ if(!['inspection','agreement'].includes(a.p_use)) return bad('Choose which to keep'); const c=i.conflicts[a.p_key]; if(!c) return bad('Nothing to choose here'); let upd=false;
      const g=(DB.agreements||[]).find(x=>x.id===c.agreement_id)||{};
      if(a.p_use==='inspection'){ const v=i.facts[a.p_key], pr=PT().find(x=>x.id===i.property_id), T=DESC.includes(a.p_key)?pr.description:pr.disclosures; i.applied[a.p_key]={v,was:T[a.p_key]??null}; T[a.p_key]=v;
        if(g.status==='draft'&&!DB.agreement_people.some(p=>p.agreement_id===g.id&&p.signed_at)){ g.answers=Object.assign({},g.answers,{[a.p_key]:v}); upd=true; DB.agreement_events.push({id:uid(),agreement_id:g.id,at:now(),actor:me.email,kind:'inspection_applied',detail:{key:a.p_key}}); } }
      delete i.conflicts[a.p_key]; i.resolved[a.p_key]={use:a.p_use,at:now()}; i.updated_at=now(); save(); return ok({agreement_updated:upd,agreement_status:g.status||null,ref:g.ref||null}); }
    if(name==='agent_inspection_finish'){ i.status='finished'; i.finished_at=i.finished_at||now(); i.updated_at=now(); save(); return ok(null); }
    if(name==='agent_inspection_send'){ const li=latestInsp(i.property_id); if(!li||!Object.keys(li.declaration).length) return bad('There are no Vendor Declaration answers to send');
      const g=(DB.agreements||[]).filter(x=>x.property_id===i.property_id&&['signed','countersigned'].includes(x.status)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?1:-1)[0]; if(!g) return bad('The agreement has to be signed first');
      let fm=PF().find(x=>x.agreement_id===g.id&&x.kind==='vendor_declaration'); if(fm&&(fm.status!=='draft'||FS().some(s=>s.form_id===fm.id))) return bad("The Vendor Declaration has been signed, so the inspection can't change it");
      const m=mergeDecl(fm?fm.data:{},li); let made=false;
      if(!fm){ fm={id:uid(),property_id:g.property_id,agreement_id:g.id,kind:'vendor_declaration',form_version:FV.vendor_declaration,status:'draft',data:m.data,agent_data:{},created_by:me.email,created_at:now(),updated_at:now(),document_id:null}; PF().push(fm); made=true; DB.agreement_events.push({id:uid(),agreement_id:g.id,at:now(),actor:me.email,kind:'form_started',detail:{form:'vendor_declaration',via:'inspection'}}); }
      else { fm.data=clearChanged(fm.data,m.data); fm.updated_at=now(); }
      i.sent_form_id=fm.id; i.sent_at=now(); DB.agreement_events.push({id:uid(),agreement_id:g.id,at:now(),actor:me.email,kind:'inspection_sent',detail:{added:m.added,updated:m.updated,kept:m.kept.length}}); save();
      return ok({form_id:fm.id,agreement_id:g.id,created:made,added:m.added,updated:m.updated,kept:m.kept}); }
  }
  if(name==='agent_reopen_property'){ const p=PT().find(x=>x.id===a.pid); if(!p||!['withdrawn','settled'].includes(p.stage)) return bad('Only a withdrawn or settled property can start again'); if(a.new_owners){ active(p.id).forEach(x=>x.role='former'); p.owners_on_title=null; p.ownership={}; p.disclosures={}; p.cycle_at=now(); /* 073's trigger fires here, before the stage goes back */ tlSync(); if(Object.keys(p.found||{}).length){ p.found={}; p.provenance={}; (DB.council_use_log||=[]).push({id:DB.council_use_log.length+1,property_id:p.id,kind:'cleared',detail:{reason:'new owners'},actor:me.email,at:now()}); }
      /* migration 016: new owners start with nothing shared */ (DB.property_documents||[]).filter(d=>d.property_id===p.id&&d.shared_at).forEach(d=>pdUpdate(d,{shared_at:null})); } p.stage='appraisal'; p.stage_at=now(); save(); return ok(null); }
  if(name==='is_agent') return ok(AGENTS.includes(me.email));
  if(name==='claim_my_agreements'){ const out=id=>(DB.agreements.find(x=>x.id===id)||{}).status!=='draft'; DB.agreement_people.forEach(p=>{ if(p.email.toLowerCase()===me.email&&!p.user_id&&out(p.agreement_id)) p.user_id=me.id;}); save(); return ok([...new Set(DB.agreement_people.filter(p=>p.user_id===me.id).map(p=>p.agreement_id))].filter(id=>DB.agreements.find(x=>x.id===id).status!=='draft')); }
  if(['vendor_forward_to_lawyer','vendor_send_to_lawyer','agent_send_to_lawyer'].includes(name)&&a.l_phone&&String(a.l_phone).trim()&&!/^[0-9+()\-. ]{6,40}$/.test(String(a.l_phone).trim())) return bad("That phone number doesn't look right");   // 030
  if(name==='vendor_forward_to_lawyer'){ if(!mine()) return bad('Not your agreement'); if(!['signed','countersigned'].includes(ag.status)) return bad('not signed'); DB.lawyer_links.push({id:uid(),agreement_id:a.a,lawyer_name:a.l_name,firm:a.l_firm,email:a.l_email,phone:a.l_phone?String(a.l_phone).trim()||null:null,sent_by:mine().legal_name,sent_at:now(),open_count:0}); save(); return ok(null);}
  if(name==='vendor_request_cancellation'){ const m=DB.agreement_people.find(p=>p.agreement_id===a.a&&p.user_id===me.id); if(!['signed','countersigned'].includes(ag.status)) return bad('state'); if(DB.cancellation_requests.some(r=>r.agreement_id===a.a&&r.status!=='processed')) return bad('A cancellation request is already with Tim'); const r={id:uid(),agreement_id:a.a,person_id:m.id,requested_by:m.legal_name,reasons:a.p_reasons||null,phone:a.p_phone,acks:a.p_acks,requested_at:now(),within_cooling_off:true,status:'requested'}; DB.cancellation_requests.push(r); save(); return ok(r.id);}
  if(name==='agent_process_cancellation'){ const r=DB.cancellation_requests.find(x=>x.id===a.rid); r.status='processed'; r.outcome=a.p_outcome; r.agent_notes=a.p_notes; r.processed_at=now(); if(a.p_outcome==='cancelled'){ const g=DB.agreements.find(x=>x.id===r.agreement_id); g.status='cancelled'; } save(); return ok(null);}
  if(name==='agent_set_legal'){ ag.legal=Object.assign({},ag.legal,{choice:a.choice}); if(['draft','parked'].includes(ag.status)) ag.status='sent'; save(); return ok(null);}
  if(name==='agent_send_to_lawyer'){ DB.lawyer_links.push({id:uid(),agreement_id:a.a,lawyer_name:a.l_name,firm:a.l_firm,email:a.l_email,phone:a.l_phone?String(a.l_phone).trim()||null:null,sent_at:now(),open_count:0}); ag.status='parked'; ag.legal=Object.assign({},ag.legal,{status:'sent',lawyer:a.l_name}); save(); return ok(uid());}
  if(name==='agent_sign_in_person'){ if(!['draft','sent'].includes(ag.status)) return bad('closed'); { const p0=DB.agreement_people.find(p=>p.id===a.pid); if(p0){ const e_=idCheckErr(a.p_snapshot,p0.legal_name,p0.id); if(e_) return bad(e_); } } if(!['have','waive'].includes((ag.legal||{}).choice)) return bad('legal'); { const an=ag.answers||{}; if(!Array.isArray(an.guide)||!Array.isArray(an.acks)||[0,1,2,3,4,5,6,7].some(i=>!an.guide.includes(String(i)))) return bad('Tick each section of the plain-English guide once you\'ve been through it together'); if([0,1,2,3,4,5,6,7,8,9,10].some(i=>!an.acks.includes(String(i)))) return bad('Tick each item under "Before signing" first'); } const pr=DB.agreement_people.find(x=>x.id===a.pid); if(!pr||pr.signed_at) return bad('signer'); if(ag.status==='draft') ag.status='sent'; pr.signed_at=now(); DB.signatures.push({id:uid(),agreement_id:a.a,person_id:pr.id,signer_role:'client',signer_name:pr.legal_name,image_path:a.p_image_path,snapshot:a.p_snapshot,snapshot_sha256:'abcdef0123456789ffff',signed_at:now()}); const rem=DB.agreement_people.filter(x=>x.agreement_id===a.a&&x.legal_name&&!x.signed_at).length; if(!rem){ag.status='signed';ag.signed_at=now();ag.cooling_off_until='2026-11-03T04:00:00Z';mkNotices(ag);} save(); return ok({remaining:rem});}
  if(!['agent_end_agency','agent_set_legal','agent_send_to_lawyer','agent_sign_in_person','vendor_request_cancellation','agent_process_cancellation'].includes(name)){ if(!mine()) return bad('Not your agreement'); if(!['sent','parked'].includes(ag.status)) return bad('closed'); }
  if(name==='vendor_save'){ Object.assign(ag.answers,a.patch); save(); return ok(null);}
  if(name==='vendor_upsert_person'){ let r; if(a.pid){ r=DB.agreement_people.find(p=>p.id===a.pid); const pl={legal_name:a.p_legal,pref_name:a.p_pref,phone:a.p_phone}; try{ guard('agreement_people',r,pl); }catch(e){ return bad(e.message); } Object.assign(r,pl); } else { r={id:uid(),agreement_id:a.a,position:9,legal_name:a.p_legal,pref_name:a.p_pref,email:a.p_email,phone:a.p_phone}; DB.agreement_people.push(r); } personSync(r); save(); return ok(null);}
  if(name==='vendor_send_to_lawyer'){ DB.lawyer_links.push({id:uid(),agreement_id:a.a,lawyer_name:a.l_name,firm:a.l_firm,email:a.l_email,phone:a.l_phone?String(a.l_phone).trim()||null:null,sent_at:now(),open_count:0}); ag.status='parked'; ag.legal=Object.assign({},ag.legal,{status:'sent',lawyer:a.l_name,firm:a.l_firm}); save(); return ok(null);}
  if(name==='vendor_set_legal'){ ag.status='sent'; ag.legal=Object.assign({},ag.legal,{choice:a.choice}); save(); return ok(null);}
  if(name==='vendor_sign'){ const m=mine(); if(m){ const e_=ownEmailErr(m.agreement_id,m); if(e_) return bad(e_); } if(!['have','waive'].includes(ag.legal.choice)) return bad('legal'); const an=ag.answers||{}; if(!Array.isArray(an.guide)||!Array.isArray(an.acks)||[0,1,2,3,4,5,6,7].some(i=>!an.guide.includes(String(i)))) return bad('Please go through each part of the agreement before signing'); if([0,1,2,3,4,5,6,7,8,9,10].some(i=>!an.acks.includes(String(i)))) return bad('Please tick each item on the Before you sign page first'); m.signed_at=now(); DB.signatures.push({id:uid(),agreement_id:a.a,person_id:m.id,signer_role:'client',signer_name:m.legal_name,image_path:a.p_image_path,snapshot:a.p_snapshot,snapshot_sha256:'abc123def4567890ffff',signed_at:now()}); const rem=DB.agreement_people.filter(p=>p.agreement_id===a.a&&p.legal_name&&!p.signed_at).length; if(!rem){ag.status='signed';ag.signed_at=now();ag.cooling_off_until='2026-10-27T04:00:00Z';mkNotices(ag);} save(); return ok({remaining:rem});}
  if(name==='agent_end_agency'){ if(ag.status!=='cancelled') ag.status='ended'; const p=PT().find(x=>x.id===ag.property_id); if(p&&!(DB.agreements||[]).some(o=>o.property_id===p.id&&o.id!==ag.id&&!['ended','cancelled'].includes(o.status))){ p.stage=a.reason==='Sold and settled'?'settled':'withdrawn'; } save(); return ok(null);}
  return bad('unknown rpc '+name);
}
// ── public council records (mirrors migrations/013_council_lookup.sql and fn/property_lookup.ts) ──
// localStorage councilResults = { "<normalised address>[|unit ref][#candidate]": <result from fn/property_lookup_core.ts> } (the test
// computes them with the real core and recorded answers); councilMode = 'offline' (the function can't be reached) or 'hang' (it
// never answers); councilDelay = ms (the function answers late).
const CL=()=>(DB.council_lookups||=[]), CUL=()=>(DB.council_use_log||=[]);
const cNorm=t=>String(t||'').toLowerCase().replace(/[^a-z0-9]+/g,' ').trim();
// localStorage mockOtherSignIn = '1': someone else has signed in in another tab since this page opened, so the database no longer sees Tim
const isAgentMe=()=>!!(S&&S.user&&AGENTS.includes(S.user.email)&&localStorage.getItem('mockOtherSignIn')!=='1');
function councilTable(op){ if(offline()) throw new Error('Failed to fetch'); if(op!=='select') throw new Error('permission denied for this table'); if(!isAgentMe()) return {data:[],error:null}; return null; }
// ── the offer form (mirrors migrations/018_offer_form.sql and fn/offer_public_handler.ts) ──
// Vendors and anyone not signed in get nothing from the offer tables. The public door is functions.invoke('offer-public') (info,
// submit) and doc-prefill's offer_condition mode (help wording a condition). localStorage mockNet names the caller's network (for
// the rate limits); offerAiMode = 'off' | 'fail' | 'unsuitable' changes the helper's answer. No email is ever sent: the
// notification is recorded in email_log with mock: true.
const DRAFT_TABLES=['offer_blanks','offer_blank_maps','offer_blank_reads','offer_terms','offer_term_changes','offer_drafts','offer_draft_approvals','offer_lawyer_lookups','offer_file_hashes'];   // migration 019
const OFFER_TABLES=['offer_links','offer_events','offer_settings','offer_clauses','offer_hits'].concat(DRAFT_TABLES,['offer_signings','offer_signers','offer_sign_taps','offer_sign_receipts','offer_sign_marks','offer_sign_reviews','offer_sign_asks','offer_rounds','offer_documents','offer_agreements','offer_mail_drafts','offer_mail_log','offer_holds','offer_requests','offer_deposit_holders','offer_sign_undos','offer_sign_redraws','offer_confirm_holds','offer_sign_taps_live','offer_sign_marks_live','offer_sign_reviews_live']);   // and migrations 023, 024 and 026
const OL=()=>(DB.offer_links||=[]), OE=()=>chainArr(DB.offer_events||=[]), OH=()=>(DB.offer_hits||=[]), PO=()=>(DB.property_offers||=[]);
const OSET=()=>{ DB.offer_settings||=[]; if(!DB.offer_settings.length) DB.offer_settings.push({id:true,ks_warn_working_days:15,ai_daily_cap:40,updated_at:now()}); const o_=DB.offer_settings[0]; if(o_.agent_phone==null) o_.agent_phone='027 562 7207'; if(o_.agent_email==null) o_.agent_email=AGENTS[0]; return o_; };   // 025: the agent's own phone and email
const offerStageOk=s=>['signed','live','under_offer'].includes(s);
const offerToken=()=>{ const b=new Uint8Array(32); crypto.getRandomValues(b); return btoa(String.fromCharCode(...b)).replace(/=+$/,'').replace(/\+/g,'-').replace(/\//g,'_'); };
const TOKEN_RE=/^[A-Za-z0-9_-]{40,64}$/;
function offerLive(tok){ if(!TOKEN_RE.test(String(tok||''))) return null; const l=OL().find(x=>x.token===tok&&x.open); if(!l) return null; const p=PT().find(x=>x.id===l.property_id); return p&&offerStageOk(p.stage)?l:null; }
const hits=(kind,net,pid,ms)=>OH().filter(h=>h.kind===kind&&Date.now()-Date.parse(h.at)<ms&&(net==null||h.net===net)&&(pid==null||h.property_id===pid)).length;
const mockNet=()=>{ try{ return localStorage.getItem('mockNet')||'net-1'; }catch(_){ return 'net-1'; } };
const nzToday0=()=>new Date().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
// offer_clean(): known fields only, each checked and capped. Throws the first problem in plain words.
function offerClean(p,agent){ const O=window.OFFERS; if(!p||typeof p!=='object'||Array.isArray(p)) throw new Error('Nothing was sent'); if(JSON.stringify(p).length>60000) throw new Error('That is more than the form can take');
  const t=v=>{ const s=String(v??'').replace(/[\u0001-\u0008\u000B\u000C\u000E-\u001F\u007F]/g,'').trim(); return s||null; };
  const cap=(v,n,what)=>{ const s=t(v); if(s&&s.length>n) throw new Error(`Please shorten ${what}: ${n} characters at most`); return s; };
  // migration 021: a condition may wait for another on the same offer ({key, after, days}); refused as the database refuses it
  if(Array.isArray(p.conditions)){ const ks=p.conditions.map(c=>c&&c.key);
    for(const c of p.conditions){ if(!c||c.after==null||c.after==='') continue; const n=c.days===''||c.days==null?null:Math.floor(+c.days);
      if(typeof c.after!=='string'||c.after===c.key||!ks.includes(c.after)) throw new Error("Please check the conditions: a condition waits for one that isn't on the offer");
      if(!(n>=1&&n<=250)) throw new Error('Please add the working days for each condition'); }
    for(const c of p.conditions){ const cp=c&&c.after?O.chainProblem(p.conditions,c.key):null; if(cp&&cp.kind==='loop') throw new Error('Please check the conditions: they wait for each other in a loop'); if(cp&&cp.kind==='deep') throw new Error('Please check the conditions: too many wait for one another in a row'); } }
  if(p.line_up!=null&&typeof p.line_up!=='boolean') throw new Error('Please check the conditions');
  const errs=O.validate(Object.assign({},p,{email:agent&&!t(p.email)?'x@x.nz':p.email}),{skipDates:true});
  if(errs.length) throw new Error(errs[0].text.replace(/\.$/,''));
  const today=nzToday0(), minDay=agent?O.addDays(today,-90):today, maxDay=O.addDays(today,1100), dOk=d=>{ if(!d) return null; if(!O.isDate(d)||d<minDay||d>maxDay) throw new Error('The date for a condition needs to be from today to three years ahead'); return d; };
  const keys=O.CONDITIONS.map(c=>c.key).concat('custom'), seen=[];
  const conds=(p.conditions||[]).map(c=>{ if(!keys.includes(c.key)||seen.includes(c.key)) throw new Error('Please check the conditions'); seen.push(c.key);
    const n=c.days===''||c.days==null?null:Math.floor(+c.days); const a=t(c.after); const d=a?null:dOk(t(c.date)); if(!d&&!(n>=1&&n<=250)) throw new Error('Please add the working days or a date for each condition');
    const o={key:c.key}; if(a){ o.after=a; o.days=n; } else if(d) o.date=d; else o.days=n; if(c.key==='technical') o.detail=cap(c.detail,300,'the kind of technical report'); if(c.key==='custom'){ const w=cap(c.wording,2000,'your condition'), r=cap(c.request,600,'your description'); if(w) o.wording=w; if(r) o.request=r; o.ai=c.ai===true; } return o; });
  const s=p.settlement||{}; const settlement=s.kind==='date'?{kind:'date',date:dOk(t(s.date))}:{kind:'relative',days:Math.floor(+s.days)};
  if(settlement.kind==='relative'&&!(settlement.days>=1&&settlement.days<=250)) throw new Error('Please add the settlement working days');
  const lw=p.lawyer||{};
  return {email:(cap(p.email,254,'your email')||'').toLowerCase()||null,phone:cap(p.phone,40,'your phone number'),seen_docs:p.seen_docs,sign:p.sign,price:+String(p.price).replace(/[$, ]/g,''),settlement,conditions:conds,lawyer_approval:seen.includes('lawyer'),
    sale_address:seen.includes('sale')?cap(p.sale_address,300,'the address'):null,kiwisaver:p.kiwisaver,entity:cap(p.entity,200,'the company or trust name'),nominee:p.nominee!==false,
    purchasers:(p.purchasers||[]).map(x=>({first:cap(x.first,120,'first names'),last:cap(x.last,120,'last name'),email:(cap(x.email,254,'email')||'').toLowerCase()||null,phone:cap(x.phone,40,'phone')})),
    chattels_add:(p.chattels_add||[]).map(x=>cap(x,200,'each chattel')).filter(Boolean),chattels_exclude:(p.chattels_exclude||[]).map(x=>cap(x,200,'each chattel')).filter(Boolean),
    gst_registered:typeof p.gst_registered==='boolean'?p.gst_registered:null,gst_number:p.gst_registered===true?cap(p.gst_number,40,'the GST number'):null,
    comments:cap(p.comments,3000,'your comments'),lawyer:{firm:cap(lw.firm,200,'the law firm'),person:cap(lw.person,200,'the lawyer'),email:(cap(lw.email,254,'email')||'').toLowerCase()||null,phone:cap(lw.phone,40,'phone')},
    related:p.related,date_help:p.date_help===true,privacy:true,v:1,...(p.line_up===true?{line_up:true}:{})}; }
const offerLabel=d=>(d.entity||(d.purchasers||[]).map(x=>((x.first||'')+' '+(x.last||'')).trim()).join(', ')).slice(0,200);
function offerRow(pid,d,source,by,prov){ const r={id:uid(),property_id:pid,agreement_id:null,received_at:now(),buyer_ref:offerLabel(d),amount:d.price,conditions:d.conditions.map(c=>c.key).join(', '),expires_at:null,status:'received',notes:null,entered_by:by,created_at:now(),updated_at:now(),
  source,submission:JSON.parse(JSON.stringify(d)),details:d,kiwisaver:d.kiwisaver,lawyer_approval:d.lawyer_approval,needs_date_help:d.date_help,related_party:d.related,province:prov||'otago',as_at:nzToday0(),read_at:source==='agent'?now():null,read_by:source==='agent'?by:null,
  suspected_spam:false,status_at:null,status_by:null,gap_override_reason:null,gap_override_by:null,gap_override_at:null,net_hash:source==='buyer'?'h:'+mockNet().length:null,notified_at:null,notify_error:null}; PO().push(r); OE().push({id:OE().length+1,property_id:pid,offer_id:r.id,at:now(),actor:by,kind:'submitted',detail:{source}}); return r; }
function offerInvoke(o){ const b=(o&&o.body)||{}, net=mockNet(); const res=(data,status)=>status&&status>=400?Promise.resolve({data:null,error:{message:String(status),context:{json:async()=>data}}}):ok(data);
  const calls=JSON.parse(localStorage.getItem('offerCalls')||'[]'); calls.push(b.action); localStorage.setItem('offerCalls',JSON.stringify(calls));
  if(offline()) return Promise.resolve({data:null,error:{message:'Failed to fetch'}});
  if(b.action==='draft'){ if(JSON.stringify(b).length>4000) return res({ok:false,error:'That is more than the helper can take.'},413); return offerDraftInvoke(o); }
  if(!['info','submit'].includes(b.action)) return res({error:'Bad request'},400);
  if(!TOKEN_RE.test(String(b.token||''))) return ok({ok:false});
  // a token that isn't live: counted per network (up to 30 an hour); a live token is never refused because of guesses
  const l=offerLive(b.token); if(!l){ if(hits('bad',net,null,36e5)<30) OH().push({at:now(),kind:'bad',net}); save(); return ok({ok:false,reason:b.action==='submit'?'closed':undefined}); }
  const p=PT().find(x=>x.id===l.property_id);
  if(b.action==='info'){ OH().push({at:now(),kind:'info',net,property_id:l.property_id}); save(); const w={}; (DB.offer_clauses||[]).forEach(c=>{ if(c.wording) w[c.key]=c.wording; }); return ok({ok:true,open:true,address:p.address,province:l.province,ks_days:OSET().ks_warn_working_days,wording:w,chattels:(l.chattels||[]).slice()}); }
  const spam=typeof b.website==='string'&&b.website.trim()!=='';   // kept, flagged for Tim, nobody emailed
  if(hits('submit',net,null,6e5)>=3||hits('submit',net,null,864e5)>=10) return ok({ok:false,reason:'busy_network'});
  if(hits('submit',null,l.property_id,6e5)>=60||hits('submit',null,l.property_id,864e5)>=200) return ok({ok:false,reason:'busy_property'});
  if(hits('submit',null,null,864e5)>=1000) return ok({ok:false,reason:'busy_site'});
  let d; try{ d=offerClean(b.offer,false); }catch(e){ return res({ok:false,error:e.message},400); } d.chattels_listed=(l.chattels||[]).slice();   // the list shown comes from the link, never the page
  OH().push({at:now(),kind:'submit',net,property_id:l.property_id}); const r=offerRow(l.property_id,d,'buyer','buyer form',l.province); r.suspected_spam=spam;
  if(!spam){ (DB.email_log||=[]).push({id:(DB.email_log.length+1),agreement_id:null,at:now(),kind:'offer_received',recipients:'tim',subject:'New offer: '+p.address,ok:true,mock:true}); r.notified_at=now(); } save();
  return ok({ok:true,ref:r.id.replace(/-/g,'').slice(0,8).toUpperCase()}); }
function offerDraftInvoke(o){ const b=(o&&o.body)||{}, net=mockNet(), m=localStorage.getItem('offerAiMode');
  const calls=JSON.parse(localStorage.getItem('offerCalls')||'[]'); calls.push('draft'); localStorage.setItem('offerCalls',JSON.stringify(calls));
  if(m==='off') return ok({ok:false,reason:'off'}); const t=String(b.text||'').trim();
  if(t.length<10||t.length>600) return Promise.resolve({data:null,error:{message:'400',context:{json:async()=>({ok:false,error:t.length<10?'Please describe what you need in a few more words.':'Please keep it under 600 characters.'})}}});
  const l=offerLive(b.token); if(!l) return ok({ok:false,reason:'closed'});
  if(hits('ai',null,null,864e5)>=OSET().ai_daily_cap) return ok({ok:false,reason:'cap'});
  if(hits('ai',net,null,36e5)>=5||hits('ai',net,null,864e5)>=12||hits('ai',null,l.property_id,36e5)>=8||hits('ai',null,l.property_id,864e5)>=20) return ok({ok:false,reason:'busy'});
  OH().push({at:now(),kind:'ai',net,property_id:l.property_id}); (DB.ai_calls||=[]).push({id:(DB.ai_calls.length+1),at:now(),purpose:'offer condition draft',model:'claude-sonnet-5-5',ok:m!=='fail',agent:'buyer form'}); save();
  if(m==='fail') return ok({ok:false,reason:'failed'});
  if(m==='unsuitable') return ok({ok:false,reason:'unsuitable',why:'That does not look like a condition for buying this property.'});
  // the helper writes the time as {timing} (fn/prefill_shared.ts), filled in from the buyer's chosen timing on the agreement
  return ok({ok:true,draft:true,wording:'This agreement is conditional upon the purchaser being satisfied that '+t.replace(/[<>]/g,'').slice(0,120)+' {timing}.',summary:'You check this before the agreement goes ahead.'}); }
function offerRpc(name,a,me){ if(!me||!AGENTS.includes(me.email)) return bad('Only Tim can do this');
  const fnd=id=>PO().find(x=>x.id===id&&x.source!=='manual'); const ev=(pid,oid,kind,detail)=>OE().push({id:OE().length+1,property_id:pid,offer_id:oid||null,at:now(),actor:me.email,kind,detail:detail||{}});
  if(name==='agent_offer_link'){ const p=PT().find(x=>x.id===a.p_property); if(!p) return bad('No such property'); let l=OL().find(x=>x.property_id===p.id);
    if(a.p_action==='open'&&!offerStageOk(p.stage)) return bad(`Offers open once the agreement is signed and the property is on the market (now: ${p.stage})`);   // refused before anything is made, as the database rolls back
    if(!l){ l={property_id:p.id,token:offerToken(),open:false,province:a.p_province||'otago',opened_at:null,closed_at:null,regenerated_at:null,updated_by:me.email,created_at:now(),updated_at:now()}; OL().push(l); ev(p.id,null,'link_made',{province:l.province}); }
    if(a.p_action==='open'){ if(!offerStageOk(p.stage)) return bad(`Offers open once the agreement is signed and the property is on the market (now: ${p.stage})`); if(!l.open){ l.open=true; l.opened_at=now(); ev(p.id,null,'link_opened'); } }
    else if(a.p_action==='close'){ if(l.open){ l.open=false; l.closed_at=now(); ev(p.id,null,'link_closed'); } }
    else if(a.p_action==='regenerate'){ l.token=offerToken(); l.regenerated_at=now(); ev(p.id,null,'link_regenerated'); }
    else if(a.p_action==='province'){ l.province=a.p_province; ev(p.id,null,'link_province',{province:a.p_province}); }
    else if(a.p_action!=='get') return bad('Unknown action');
    l.updated_at=now(); return ok({property_id:p.id,token:l.token,open:l.open,live:l.open&&offerStageOk(p.stage),province:l.province,stage:p.stage}); }
  if(name==='agent_offer_chattels'){ const p=PT().find(x=>x.id===a.p_property); if(!p) return bad('No such property'); if(!Array.isArray(a.p_items)||a.p_items.length>60) return bad('Up to 60 chattels');
    if(a.p_items.some(x=>String(x??'').trim().length>200)) return bad('Please shorten each chattel: 200 characters at most'); const items=a.p_items.map(x=>String(x??'').trim()).filter(Boolean);
    offerRpc('agent_offer_link',{p_property:p.id,p_action:'get'},me); const l=OL().find(x=>x.property_id===p.id); const before=l.chattels||[]; l.chattels=items; ev(p.id,null,'chattels',{before,after:items}); return ok(items); }
  if(name==='agent_offer_add'){ const p=PT().find(x=>x.id===a.p_property); if(!p) return bad('No such property'); let d; try{ d=offerClean(a.p_offer,true); }catch(e){ return bad(e.message); } const l=OL().find(x=>x.property_id===p.id); d.chattels_listed=((l&&l.chattels)||[]).slice(); return ok(offerRow(p.id,d,'agent',me.email,l&&l.province).id); }
  if(name==='agent_offer_correct'){ const o=fnd(a.p_offer); if(!o) return bad('No such offer'); if((DB.offer_agreements||[]).some(x=>x.offer_id===o.id)) return bad("The agreement has been made, so the offer can't be corrected. The agreed terms are kept with the agreement");
    // migration 021: with p_expected (the details as the screen loaded them), refused when the offer has changed since
    if('p_expected' in a&&(a.p_expected==null||JSON.stringify(canonJ(o.details))!==JSON.stringify(canonJ(a.p_expected)))) return bad('The offer has changed since this screen opened, so nothing was saved. Go back to the offer, open the newest draft and try again'); const note=String(a.p_note||'').trim(); if(note.length<3||note.length>500) return bad('Say what changed and how you heard (3 to 500 characters)');
    let d; try{ d=offerClean(a.p_details,true); }catch(e){ return bad(e.message); } d.chattels_listed=(o.details.chattels_listed||[]).slice(); const before=o.details; Object.assign(o,{details:d,amount:d.price,conditions:d.conditions.map(c=>c.key).join(', '),buyer_ref:offerLabel(d),kiwisaver:d.kiwisaver,lawyer_approval:d.lawyer_approval,needs_date_help:d.date_help,related_party:d.related,updated_at:now()}); ev(o.property_id,o.id,'corrected',{note,before,after:d}); return ok(d); }
  if(name==='agent_offer_status'){ const o=fnd(a.p_offer); if(!o) return bad('No such offer'); if(!['withdrawn','lapsed','received'].includes(a.p_status)) return bad('Choose withdrawn or lapsed'); const at=a.p_at||now();
    if((DB.offer_agreements||[]).some(x=>x.offer_id===o.id)) return bad("The agreement has been made, so it can't be marked here. Talk to the lawyers");
    if(Date.parse(at)>Date.now()+3e5||Date.parse(at)<Date.parse(o.received_at)-6e4) return bad('The time needs to be between when the offer came in and now'); const from=o.status;
    const off_=['withdrawn','lapsed'].includes(a.p_status), stopped=off_?stopSignings(o.id,null,me.email,'The offer was marked '+a.p_status,'withdrawn'):0; if(off_) docClose(o.id,me.email,'The offer was marked '+a.p_status);   // migration 021: open links stop working; a fresh copy is needed
    o.status=a.p_status; o.status_at=a.p_status==='received'?null:at; o.status_by=me.email; ev(o.property_id,o.id,'status',{from,to:a.p_status,at,note:(a.p_note||'').trim()||null,stopped}); return ok(null); }
  if(name==='agent_offer_read'){ const o=PO().find(x=>x.id===a.p_offer); if(!o) return bad('No such offer'); if(!o.read_at){ o.read_at=now(); o.read_by=me.email; ev(o.property_id,o.id,'read'); } return ok(null); }
  if(name==='agent_offer_gap'){ const o=fnd(a.p_offer); if(!o) return bad('No such offer'); const r=String(a.p_reason||'').trim()||null; if(r&&(r.length<5||r.length>500)) return bad('Give your reason (5 to 500 characters)');
    o.gap_override_reason=r; o.gap_override_by=r?me.email:null; o.gap_override_at=r?now():null; ev(o.property_id,o.id,r?'gap_override':'gap_override_cleared',{reason:r}); return ok(null); }
  if(name==='agent_offer_not_spam'){ const o=fnd(a.p_offer); if(!o) return bad('No such offer'); if(o.suspected_spam){ o.suspected_spam=false; o.read_at=null; o.read_by=null; ev(o.property_id,o.id,'not_spam'); } return ok(null); }
  if(name==='agent_offer_settings'){ const n=+a.p_ks_days; if(!(n>=1&&n<=60)||n!==Math.floor(n)) return bad('Choose 1 to 60 working days'); Object.assign(OSET(),{ks_warn_working_days:n,updated_by:me.email,updated_at:now()}); return ok(null); }
  if(name==='agent_offer_clause'){ if(!['electrical','technical','sale','sdd'].includes(a.p_key)) return bad('Only your own clauses are held here'); const w=String(a.p_wording||'').trim()||null; if(w&&w.length>4000) return bad('That wording is too long (4,000 characters at most)');
    DB.offer_clauses||=[]; const c=DB.offer_clauses.find(x=>x.key===a.p_key); if(c) Object.assign(c,{wording:w,updated_by:me.email,updated_at:now()}); else DB.offer_clauses.push({key:a.p_key,wording:w,updated_by:me.email,updated_at:now()}); return ok(null); }
  return bad('unknown rpc '+name); }
function councilInvoke(o){ const mode=localStorage.getItem('councilMode');
  if(mode==='offline'||offline()) return Promise.resolve({data:null,error:{name:'FunctionsFetchError',message:'Failed to send a request to the Edge Function'}});
  if(mode==='hang') return new Promise(()=>{});
  if(!isAgentMe()) return Promise.resolve({data:null,error:{name:'FunctionsHttpError',message:'Edge Function returned a non-2xx status code'}});
  const b=(o&&o.body)||{}; if(b.mode!=='lookup') return ok({ok:true,suggestions:[]});
  const all=JSON.parse(localStorage.getItem('councilResults')||'{}'); const asked=String(b.address||'').replace(/\s+/g,' ').trim();
  const key=cNorm(asked)+(b.unit_ref?'|'+b.unit_ref:'')+(b.candidate!=null?'#'+b.candidate:'');
  // (15 Dec 2026) each lookup's body is kept in councilBodies; a pick sent with a finder is looked for as key@finder first
  const bodies=JSON.parse(localStorage.getItem('councilBodies')||'[]'); bodies.push(b); localStorage.setItem('councilBodies',JSON.stringify(bodies));
  const result=(b.finder&&all[key+'@'+b.finder])||all[key]||{status:'not_found',asked,values:[],sources:[],links:[],info:[]};
  const row={id:uid(),property_id:b.property_id||null,asked,asked_norm:cNorm(asked),matched_address:result.matched_address||null,council:result.council||null,status:result.status,result:JSON.parse(JSON.stringify(result)),created_by:S.user.email,created_at:now()};
  CL().push(row); save(); const resp={ok:true,saved:true,lookup_id:row.id,created_at:row.created_at,result};
  const dl=+localStorage.getItem('councilDelay')||0; return dl?new Promise(r=>setTimeout(()=>r({data:resp,error:null}),dl)):ok(resp); }
const cSame=(f,a,b)=>{ const n=x=>String(x??'').trim(); if(f==='pLand'&&/^\d+(\.\d+)?$/.test(n(a))&&/^\d+(\.\d+)?$/.test(n(b))) return Math.round(+n(a))===Math.round(+n(b)); return n(a).toLowerCase().replace(/[^a-z0-9]/g,'')===n(b).toLowerCase().replace(/[^a-z0-9]/g,''); };
// council_addr_key() and council_addr_fits()
function cAddrKey(t){ const v=String(t||'').toLowerCase().replace(/^\s*(flat|unit|apartment|apt)\.?\s*([0-9]+[a-z]?|[a-z])\s*,?\s+/,'$2/').replace(/[^a-z0-9/ ]+/g,' '); const m=v.match(/^\s*(?:([0-9]+[a-z]?|[a-z])\s*\/\s*)?([0-9]+[a-z]?)\s+([a-z]+)/); return m?{unit:m[1]||null,number:m[2],street:m[3]}:null; }
// council_addr_towns(): what follows the first comma, without postcodes
const cTowns=t=>{ const x=String(t||'').split(',').slice(1).map(s=>cNorm(s.replace(/[0-9]+/g,''))).filter(Boolean); return x.length?x:null; };
function cFits(prop,look,chosen){ const a=cAddrKey(prop), b=cAddrKey(look); if(!a||!b) return cNorm(prop).length>=3&&cNorm(prop)===cNorm(look);
  const ta=cTowns(prop), tb=cTowns(look);
  return a.number===b.number&&a.street===b.street&&(!ta||!tb||ta.some(x=>tb.includes(x)))&&(!b.unit?true:!a.unit?!!chosen:a.unit===b.unit); }
const lookFits=(prop,l)=>{ const ch=!!(l.result||{}).unit_ref; return cFits(prop,l.asked,ch)||cFits(prop,l.matched_address,ch)||cFits(prop,(l.result||{}).unit_address,ch); };
const DAY30=30*864e5;
function councilRpc(name,a,me){ if(offline()) return bad('Failed to fetch'); if(!me||!AGENTS.includes(me.email)) return bad('Agent only');
  if(name==='agent_council_cached'){ const n=cNorm(a.p_asked), pid=a.p_property||null, addr=pid?(PT().find(x=>x.id===pid)||{}).address:null;
    const L=CL().filter(l=>l.status==='ok'&&Date.now()-Date.parse(l.created_at)<DAY30&&((pid&&l.property_id===pid&&lookFits(addr,l)&&lookFits(a.p_asked,l))||(n.length>=3&&(!l.property_id||l.property_id===pid)&&(l.asked_norm===n||cNorm(l.matched_address)===n)&&(!pid||lookFits(addr,l)))))
      .sort((x,y)=>((pid&&y.property_id===pid)-(pid&&x.property_id===pid))||(x.created_at<y.created_at?1:-1));
    const r=L[0]; return ok(r?{id:r.id,property_id:r.property_id,asked:r.asked,matched_address:r.matched_address,council:r.council,status:r.status,result:r.result,created_at:r.created_at}:null); }
  // councilAcceptFail = '1': the next accept fails as with no signal (for the retry test)
  if(name==='agent_council_accept'&&localStorage.getItem('councilAcceptFail')==='1'){ localStorage.removeItem('councilAcceptFail'); return bad('Failed to fetch'); }
  if(name==='agent_council_accept'){ const l=CL().find(x=>x.id===a.p_lookup); if(!l) return bad('Lookup not found'); if(l.property_id&&l.property_id!==a.p_property) return bad('That lookup is for another property');
    if(l.status!=='ok') return bad('Nothing usable was found in that lookup'); if(Date.now()-Date.parse(l.created_at)>=DAY30) return bad('That lookup is more than 30 days old. Look again first');
    const p=PT().find(x=>x.id===a.p_property); if(!p) return bad('Property not found');
    if(!lookFits(p.address,l)) return bad(`That lookup is for ${(l.result||{}).unit_address||l.matched_address||l.asked}, but the property file says ${p.address}. Look up the file's address, or correct the address first`);
    const keys=[...new Set(a.p_keys||[])].sort(); if(!keys.length) return bad('Tick at least one'); if(keys.length>80) return bad('Too many at once');
    const rep=a.p_replace||[], keep=a.p_keep||[], who=me.email;
    const ag=(DB.agreements||[]).filter(g=>g.property_id===p.id&&live(g)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?1:-1)[0];
    const agSigned=!!ag&&(['signed','countersigned'].includes(ag.status)||DB.agreement_people.some(x=>x.agreement_id===ag.id&&x.signed_at)), agDraft=!!ag&&!agSigned&&ag.status==='draft';
    const agC=ag?Object.assign({},ag.config):{}, agA=ag?Object.assign({},ag.answers):{}; const agKeys=[], left=[];
    const f=Object.assign({},p.found), pv=Object.assign({},p.provenance), desc=Object.assign({},p.description); let title=p.title_ref, legal=p.legal_description;
    const out={written:[],stored:[],kept:[],conflicts:[],skipped:[]};
    for(const k of keys){ if(!/^[a-z0-9_]{1,60}$/.test(k)){ out.skipped.push(k); continue; } let it=((l.result||{}).values||[]).find(x=>x.key===k);
      if(!it||!['string','number'].includes(typeof it.value)){ out.skipped.push(k); continue; } it=JSON.parse(JSON.stringify(it)); let v=String(it.value).trim(); if(!v||v.length>1000){ out.skipped.push(k); continue; }
      const field={title_ref:'title_ref',legal_description:'legal_description',land_area:'pLand'}[k]||null;
      if(field==='pLand'){ if(!/^\d+(\.\d+)?$/.test(v)){ out.skipped.push(k); continue; } v=String(Math.round(+v)); }
      let doWrite=false;
      if(field){ const cur=field==='title_ref'?title:field==='legal_description'?legal:desc.pLand; const held=!ag?null:field==='title_ref'?agC.title:field==='pLand'?agA.pLand:null;
        const dF=String(cur??'').trim()!==''&&!cSame(field,cur,v), dA=String(held??'').trim()!==''&&!cSame(field,held,v);
        if(agSigned&&dA){ if(keep.includes(k)) out.kept.push(k); else { out.conflicts.push({key:k,label:it.label,found:v,current:held,where:'signed_agreement',ref:ag.ref}); continue; } }
        else if(dF||dA){ if(rep.includes(k)) doWrite=true; else if(keep.includes(k)) out.kept.push(k); else { out.conflicts.push({key:k,label:it.label,found:v,current:dA?held:cur,where:dA?(agDraft?'agreement':'agreement_sent'):'file',ref:dA?ag.ref:null}); continue; } }
        else doWrite=true;
        if(doWrite){ const prev=pv[field]; const was=prev&&prev.from==='public_records'&&cSame(field,cur,prev.value)?prev.was:(String(cur??'').trim()||null);
          pv[field]={from:'public_records',key:k,value:v,source:it.source,source_name:it.source_name,source_url:it.source_url,as_of:it.as_of,as_of_label:it.as_of_label,fetched_at:it.fetched_at,at:now(),was};
          if(field==='title_ref') title=v; else if(field==='legal_description') legal=v; else desc.pLand=v;
          if(ag&&['title_ref','pLand'].includes(field)&&!cSame(field,held,v)){ if(agDraft){ if(field==='title_ref') agC.title=v; else agA.pLand=v; agKeys.push(k); } else if(!agSigned) left.push({key:k,ref:ag.ref,status:ag.status,says:held}); }
          out.written.push(k); } }
      const LIM='Not a substitute for a LIM.'; if(['hazard','zone'].includes(it.kind)&&!(it.note||'').includes(LIM)) it.note=((it.note||'')+' '+LIM).trim();
      else if(it.kind==='valuation'&&!(it.note||'').includes('not a market value')) it.note=('Council rating valuation (as at '+(it.as_of_label||'date not given')+'), not a market value. '+(it.note||'')).trim();
      else if(it.kind==='rates'&&!(it.note||'').includes('rates notice')) it.note=('Rates as the council publishes them (as at '+(it.as_of_label||'date not given')+'). Check the latest rates notice. '+(it.note||'')).trim();
      delete it.lookup_id; delete it.used_by;
      f[k]=Object.assign(it,{value:field==='pLand'?+v:it.value,field,written:doWrite,matched_address:l.matched_address,unit_address:(l.result||{}).unit_address||null,council:l.council,used_at:now()}); out.stored.push(k); }
    Object.assign(p,{found:f,provenance:pv,title_ref:title,legal_description:legal,description:desc,updated_at:now()});
    if(agKeys.length){ const old=JSON.parse(JSON.stringify(ag)); ag.config=agC; ag.answers=agA; syncAgreement(ag,old); DB.agreement_events.push({id:uid(),agreement_id:ag.id,at:now(),actor:who,kind:'public_records_applied',detail:{keys:agKeys}}); }
    if(!l.property_id) l.property_id=p.id;
    if(out.stored.length) CUL().push({id:CUL().length+1,property_id:p.id,lookup_id:l.id,kind:'used',keys:out.stored,detail:{written:out.written,kept:out.kept,agreement_updated:agKeys,agreement_left:left},actor:who,at:now()});
    save(); return ok(Object.assign(out,{agreement_updated:agKeys.length>0,agreement_left:left,ref:ag?ag.ref:null})); }
  if(name==='agent_council_remove'){ const p=PT().find(x=>x.id===a.p_property); if(!p) return bad('Property not found'); const e=(p.found||{})[a.p_key]; if(!e) return bad("That value isn't on the property file");
    // only a value written to its field gives that field back; a kept one (written false) leaves the field and its provenance alone
    const field=e.field||null, pv=Object.assign({},p.provenance), desc=Object.assign({},p.description); let restored=false, keptBy=null;
    if(field&&e.written===true&&pv[field]&&pv[field].key===a.p_key){ const pr=pv[field]; delete pv[field]; const cur=field==='title_ref'?p.title_ref:field==='legal_description'?p.legal_description:desc.pLand;
      if(cSame(field,cur,pr.value)){ const ag=(DB.agreements||[]).filter(g=>g.property_id===p.id&&live(g)).sort((x,y)=>(x.created_at||'')<(y.created_at||'')?1:-1)[0]; const held=!ag?null:field==='title_ref'?(ag.config||{}).title:field==='pLand'?(ag.answers||{}).pLand:null;
        if(String(held??'').trim()&&cSame(field,held,pr.value)) keptBy=ag.ref; else { if(field==='title_ref') p.title_ref=pr.was??null; else if(field==='legal_description') p.legal_description=pr.was??null; else if(pr.was==null) delete desc.pLand; else desc.pLand=pr.was; restored=true; } } }
    const f=Object.assign({},p.found); delete f[a.p_key]; Object.assign(p,{found:f,provenance:pv,description:desc,updated_at:now()});
    CUL().push({id:CUL().length+1,property_id:p.id,lookup_id:null,kind:'removed',keys:[a.p_key],detail:{value:e.value,field,restored,agreement_holds:keptBy},actor:me.email,at:now()}); save();
    return ok({removed:a.p_key,field,restored,agreement_holds:keptBy}); }
  return bad('unknown rpc '+name); }
// ── photos and documents on the property file (mirrors migrations/016_property_repository.sql) ──
// Storage: the 'property-files' bucket keeps each file's size and type in DB.storage_objects (as storage.objects does) and the
// bytes in memory (window.__repoBlobs, for the tests to inspect). Kinds come from src/repo-core.js (the test checks that list
// against repo_kinds in the migration). localStorage mockOffline = '1' fails uploads and the repository calls as with no
// signal; mockDropReply = 'N' files the next N items but answers as if the signal dropped, so the phone never hears back.
const RB='property-files', PNG1='data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=';
const RKS=()=>(window.REPO&&window.REPO.KINDS)||[];
const RKS_ALL=()=>RKS().concat((window.REPO&&window.REPO.SPECIAL_KINDS)||[]);   // migration 019 adds the REINZ agreement blank, filed only from the Offers tile
const rk=k=>{ const L=RKS_ALL(), i=L.findIndex(x=>x[0]===k); return i<0?null:{kind:L[i][0],folder:L[i][1],shareable:!!L[i][2],exportable:!!L[i][3],position:i}; };
const repoShareable=(kind,source)=>source!=='generated'&&!!(rk(kind)||{}).shareable;
const PD=()=>(DB.property_documents||=[]), PDE=()=>(DB.property_document_events||=[]), SO=()=>(DB.storage_objects||={});
const meEmail=()=>(S&&S.user&&S.user.email)||'system';
const STORED_MIME=['application/pdf','image/jpeg','image/png','image/webp','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','application/msword','application/vnd.ms-excel','text/plain','text/csv'];
const netFail=()=>Promise.resolve({data:null,error:{message:'Failed to fetch'}});
function pdLog(d,kind,detail){ PDE().push({id:PDE().length+1,property_id:d.property_id||null,contact_id:d.contact_id||null,document_id:d.id||null,at:now(),actor:meEmail(),kind,detail:detail||{}}); }   // 063: with the person for a person's file
// 063: a file sits on one property or with one person (a buyer's photos, post screenshots and documents); a person's file is only these
// kinds, only one Tim uploaded, never shared, never read, never part of an inspection, and kept under people/<person>/
const PERSON_KINDS=['Photo','Post or listing screenshot','Other'];
let PERSON_JOIN=false;   // app.person_join: only "Same person" (and a late file following a joined person) moves a person's file
function pdPersonCheck(n,insert){ if(!!n.property_id===!!n.contact_id) throw new Error('A file sits on one property or with one person');
  if(!n.contact_id) return false;
  if(n.bucket!==RB||n.source!=='uploaded') throw new Error("A person's file is one added from their page or their goal");
  if(!n.kind||!PERSON_KINDS.includes(n.kind)) throw new Error("A person's file is a photo, a screenshot or a document");
  if(n.shared_at) throw new Error("A person's file is never shared");
  if(n.inspection_id) throw new Error("A person's file is not part of an inspection");
  if(n.read_result!=null) throw new Error("A person's file is kept, not read");
  // (after the reviews) exactly people/<person>/photos|docs/<one name>, the name letters, digits, dot, underscore and dash, and never
  // just "." or ".." (two dots inside a name, "Offer..notes.pdf", are fine)
  const exact=(pth,cid)=>{ const m=new RegExp('^people/'+String(cid).replace(/[^0-9a-f-]/gi,'')+'/(photos|docs)/([A-Za-z0-9._-]+)$').exec(String(pth||'')); return !!m&&m[2]!=='.'&&m[2]!=='..'; };
  if(insert&&!exact(n.path,n.contact_id)) throw new Error("A file must sit in its own person's folder");
  if(n.thumb_path&&!exact(n.thumb_path,String(n.path).split('/')[1])) throw new Error('A preview must sit beside its file');
  return true; }
// person_kept(): the record a person was joined to by "Same person" (following each join, at most 8), or the person themself
function personKept(cid){ let cur=cid; for(let i=0;i<8;i++){ const c=CT().find(x=>x.id===cur); const to=c&&c.archived_at&&(c.custom||{}).joined_to; if(!to||to===cur||!CT().some(x=>x.id===to)) return cur; cur=to; } return cur; }
// lead_card_fits(): may this item be this goal's card picture now?
function leadCardFits(l,id){ const d=id&&PD().find(x=>x.id===id); if(!l||!d||d.archived_at||!d.thumb_path||!['Photo','Post or listing screenshot'].includes(d.kind)) return false;
  return (l.kind==='seller'&&!!d.property_id&&d.property_id===l.property_id)||(l.kind==='buyer'&&!!d.contact_id&&(d.contact_id===l.contact_id||(DB.lead_people||[]).some(x=>x.lead_id===l.id&&x.contact_id===d.contact_id))); }
// 080: a home's one photo order. PHOTO_ORDER is app.photo_order: only agent_photo_order_save turns it on, and nothing else gives a photo a place
let PHOTO_ORDER=false; const PLACE_MSG="A home's photos are put in order together";
const uCmp=(a,b)=>a<b?-1:a>b?1:0, pdMs=d=>Date.parse(d.taken_at||d.created_at)||0;
const homeSort=(a,b)=>((a.position??Infinity)===(b.position??Infinity)?0:(a.position??Infinity)-(b.position??Infinity))||pdMs(a)-pdMs(b)||(Date.parse(a.created_at)||0)-(Date.parse(b.created_at)||0)||uCmp(a.id,b.id);
const homeOrd=pid=>PD().filter(d=>d.property_id===pid&&d.kind==='Photo'&&d.source!=='generated').sort(homeSort);   // home_photo_order (the removed ones among them)
// home_photos_sorted: exactly the same members; one no longer a photo of the home last; a home with no order set leaves the list as it is
function homeSorted(pid,list){ if(!pid||!Array.isArray(list)||list.length<2) return list; const L=homeOrd(pid); if(!L.some(d=>!d.archived_at&&d.position!=null)) return list;
  const at=new Map(L.map((d,i)=>[d.id,i])); return list.map((v,i)=>[v,i]).sort((a,b)=>(at.get(a[0])??1e9)-(at.get(b[0])??1e9)||a[1]-b[1]).map(x=>x[0]); }
// home_photo_list and home_photo_join_place: a join of two files (097) puts the photos that come after the kept home's, in their own home's order
const homeHas=pid=>homeOrd(pid).some(d=>!d.archived_at&&d.position!=null);
function homeList(pid){ const L=homeOrd(pid); if(homeHas(pid)) return L; const v=(DB.appraisal_views||[]).filter(x=>x.property_id===pid&&!(DB.record_shelf||[]).some(r=>r.kind==='appraisal'&&r.record_id===x.id&&r.state==='removed')&&[].concat(((x.setup||{}).home||{}).photos||[]).some(i=>L.some(d=>d.id===i))).sort((a,b)=>(+(a.status==='sent')-+(b.status==='sent'))||(Date.parse(b.updated_at)||0)-(Date.parse(a.updated_at)||0))[0];
  const ch=v?v.setup.home.photos:[], at=d=>{ const i=ch.indexOf(d.id); return i<0?1e9:i; }; return L.map((d,i)=>[d,i]).sort((a,b)=>at(a[0])-at(b[0])||a[1]-b[1]).map(x=>x[0]); }
function homeJoinPlaces(go,keep){ if(!homeHas(go)&&!homeHas(keep)) return; const a=homeList(keep), b=homeList(go); a.forEach((d,i)=>{ d.position=i+1; }); b.forEach((d,i)=>{ d.position=1000001+i; }); }
// the trigger appraisal_photo_order: whatever writes an unsent appraisal's set-up or sections keeps its photos in the home's order
function avSorted(pid,setup,sections){ const c=v=>v==null?v:JSON.parse(JSON.stringify(v)), st=c(setup), se=c(sections);
  if(st&&st.home&&Array.isArray(st.home.photos)) st.home.photos=homeSorted(pid,st.home.photos);
  if(Array.isArray(se)) se.forEach(s=>{ if(s&&s.type==='home'&&Array.isArray(s.photos)) s.photos=homeSorted(pid,s.photos); });
  return {setup:st,sections:se}; }
function avSort(r){ if(!r||r.status==='sent'||!r.property_id) return r; const x=avSorted(r.property_id,r.setup,r.sections); if(r.setup!==undefined) r.setup=x.setup; if(r.sections!==undefined) r.sections=x.sections; return r; }
// localStorage mockHomeCalls: every call of the four functions that reached the database, for the tests
const homeCall=(name,a)=>{ try{ const l=JSON.parse(localStorage.getItem('mockHomeCalls')||'[]'); l.push({name,a}); localStorage.setItem('mockHomeCalls',JSON.stringify(l)); }catch(_){} };
function homeRpc(name,a){ if(offline()) return netFail(); homeCall(name,a);
  const ids=(a.p_ids||[]).slice(), V=()=>(DB.appraisal_views||=[]), M=()=>(DB.appraisal_media||=[]);
  if(name==='agent_photo_order_save'){
    if(!isAgentMe()) return bad("Only Tim can put a home's photos in order"); if(!ids.length) return bad('No photos to put in order'); if(ids.length>2000) return bad('Too many photos at once');
    if(!PT().some(p=>p.id===a.p_property)) return bad('Property not found');
    const all=homeOrd(a.p_property), live=all.filter(d=>!d.archived_at); if(!live.some(d=>ids.includes(d.id))) return bad('None of those photos is on this home now. Open the page again');
    // the ones sent, in the order sent (once each), then any the page didn't know of; a removed one stays just after the one it followed
    const sent=[...new Set(ids)].map(x=>live.find(d=>d.id===x)).filter(Boolean), want=sent.concat(live.filter(d=>!sent.includes(d))), out=[], after=new Map(); let last=null;
    all.forEach(d=>{ if(!d.archived_at) last=d.id; else { if(!after.has(last)) after.set(last,[]); after.get(last).push(d); } });
    out.push(...(after.get(null)||[])); want.forEach(d=>out.push(d,...(after.get(d.id)||[])));
    PHOTO_ORDER=true; try{ out.forEach((d,i)=>{ if(d.position!==i+1) pdUpdate(d,{position:i+1}); }); } finally { PHOTO_ORDER=false; }
    let moved=0, kept=0; V().filter(v=>v.property_id===a.p_property&&v.status!=='sent').forEach(v=>{ const x=avSorted(v.property_id,v.setup,v.sections); if(same(x.setup,v.setup)&&same(x.sections,v.sections)) return;
      if(apprWording([v.title,x.sections,v.fields,x.setup,v.prepared_for||'',v.address||''])){ kept++; return; } v.setup=x.setup; v.sections=x.sections; v.updated_at=now(); moved++; });
    save(); return ok({ids:want.map(d=>d.id),appraisals:moved,not_followed:kept}); }
  if(name==='agent_photos_do'){
    if(!isAgentMe()) return bad("Only Tim can change a home's photos"); if(!['room','share','remove','restore'].includes(a.p_do)) return bad('Choose what to do with the photos');
    const uq=[...new Set(ids)]; if(!uq.length) return bad('Choose a photo first'); if(uq.length>500) return bad('Too many photos at once'); if(!PT().some(p=>p.id===a.p_property)) return bad('Property not found');
    const keepD=JSON.stringify(PD()), keepE=JSON.stringify(PDE()), undo=m=>{ DB.property_documents=JSON.parse(keepD); DB.property_document_events=JSON.parse(keepE); return bad(m); }; let n=0, shared=0;   // all or nothing
    for(const d of PD().filter(x=>uq.includes(x.id)&&x.property_id===a.p_property&&x.kind==='Photo').sort((x,y)=>uCmp(x.id,y.id))){ const nm=d.title||d.name; n++;
      if(d.archived_at&&['room','share'].includes(a.p_do)) return undo('"'+nm+'" has been removed, so nothing was changed. Open the page again'); if(a.p_do==='remove'&&d.shared_at) shared++;
      try{ if(a.p_do==='room'){ const v=String(a.p_room??'').trim(); pdUpdate(d,{room:v?v.slice(0,60):null}); }
        else if(a.p_do==='share'){ if(d.bucket!==RB) throw new Error('Only a file added under Photos and documents can be shared'); pdUpdate(d,{shared_at:d.shared_at||now()}); }
        else pdUpdate(d,{archived_at:a.p_do==='remove'?(d.archived_at||now()):null}); }
      catch(e){ return undo('"'+nm+'": '+e.message+'. Nothing was changed on any of the photos'); } }
    if(n!==uq.length) return undo('One of those is no longer a photo on this home, so nothing was changed. Open the page again');
    save(); return ok({n,were_shared:shared}); }
  // a comparable's photos: drafts only
  const order=name==='agent_appraisal_photo_order'; if(!isAgentMe()) return bad('Only Tim can change an appraisal'); if(!ids.length) return bad(order?'No photos to put in order':'Choose a photo first');
  const v=V().find(x=>x.id===a.p_appraisal); if(!v) return bad('Appraisal not found'); if(v.status==='sent') return bad(SENT_MSG);
  if(!(DB.appraisal_comps||[]).some(c=>c.id===a.p_comp&&c.appraisal_id===a.p_appraisal)) return bad("That comparable isn't on this appraisal"); const mine=M().filter(m=>m.comp_id===a.p_comp);
  if(order){ const uq=[...new Set(ids)].map(x=>mine.find(m=>m.id===x)).filter(Boolean); if(!uq.length) return bad('None of those photos is on this comparable now. Open the page again');
    const rest=mine.filter(m=>!uq.includes(m)).sort((x,y)=>(+!!y.cover - +!!x.cover)||(x.position||0)-(y.position||0)||uCmp(x.created_at,y.created_at)||uCmp(x.id,y.id)); uq.concat(rest).forEach((m,i)=>{ m.position=i+1; m.cover=false; });
    save(); return ok({ids:uq.concat(rest).map(m=>m.id)}); }
  const gone=mine.filter(m=>ids.includes(m.id)); DB.appraisal_media=M().filter(m=>!gone.includes(m)); save(); return ok({n:gone.length,paths:gone.map(m=>m.path)}); }
// guard_property_document() on insert
function pdInsertRow(x){ x.bucket=x.bucket||'private'; x.contact_id=x.contact_id||null; x.property_id=x.property_id||null; x.folder=(rk(x.kind)||{}).folder||null;
  if(!pdPersonCheck(x,true)&&x.bucket===RB&&!String(x.path||'').startsWith('properties/'+x.property_id+'/')) throw new Error("A file must sit in its own property's folder");
  if(x.position!=null&&!PHOTO_ORDER) throw new Error(PLACE_MSG); x.position=x.position??null;   // 080
  if(x.shared_at||x.archived_at) throw new Error('Share or remove an item after it is filed');
  x.shared_by=null; x.archived_by=null; x.shared_at=null; x.archived_at=null; return x; }
// guard_property_document() and log_property_document() on update
function pdUpdate(o,patch){ const n=Object.assign({},o,patch), who=meEmail();
  n.folder=(rk(n.kind)||{}).folder||null;
  if(!pdPersonCheck(n,false)){   // 063: a person's file has its own rules (above)
  // 097: a joined file's stays in the folder it was filed in (its path never changes, below), its preview beside it
  if(n.thumb_path&&!String(n.thumb_path).startsWith('properties/'+(o.bucket===RB&&/^properties\/[^/]+\//.test(o.path||'')?String(o.path).split('/')[1]:n.property_id)+'/')) throw new Error("A preview must sit in its own property's folder"); }
  // 063: a file never moves between a property and a person, and only "Same person" moves a person's file to another person
  if(!same(n.contact_id??null,o.contact_id??null)&&!(o.contact_id&&n.contact_id&&PERSON_JOIN)) throw new Error("Where a file is kept, what it is and its fingerprint can't change");
  if((n.position??null)!==(o.position??null)&&(n.contact_id||n.kind!=='Photo'||!PHOTO_ORDER)) throw new Error(PLACE_MSG);   // 080
  if(o.source==='generated'){ const strip=x=>{ const c=Object.assign({},x); delete c.updated_at; delete c.folder; return canon(c); }; if(strip(n)!==strip(o)) throw new Error('A signed document is kept exactly as it was filed'); }
  if(['id','property_id','path','bucket','source','created_at','created_by','client_key','inspection_id'].some(k=>!same(n[k],o[k]))||['thumb_path','sha256','size_bytes','mime_type','taken_at'].some(k=>o[k]!=null&&!same(n[k],o[k]))) throw new Error("Where a file is kept, what it is and its fingerprint can't change");
  if(n.bucket===RB&&!rk(n.kind)) throw new Error('Choose a kind from the list');
  if(o.kind==='REINZ agreement blank'&&(n.kind!==o.kind||n.shared_at)) throw new Error('An agreement blank stays an agreement blank, and is never shared');   // guard_blank_document (019)
  if(n.kind==='REINZ agreement blank'&&o.kind!==n.kind) throw new Error("Load an agreement blank from the property's Offers tile");
  if(o.kind==='Comparables or market report'&&(n.kind!==o.kind||n.shared_at)) throw new Error('A comparables or market report stays one, and is never shared');   // guard_report_document (035)
  if(n.kind==='Comparables or market report'&&o.kind!==n.kind) throw new Error("Add a comparables or market report from an appraisal's Comparables screen");
  if(n.archived_at&&!o.archived_at){ n.shared_at=null; n.shared_by=null; n.archived_by=who; }
  if(!n.archived_at) n.archived_by=null;
  if(n.shared_at){ if(n.archived_at) throw new Error("A removed item can't be shared"); if(n.bucket!==RB) throw new Error('Only a file added under Photos and documents can be shared'); if(!repoShareable(n.kind,n.source)) throw new Error('This kind of item is never shared with the vendors');
    if(!o.shared_at) n.shared_by=who; else { n.shared_at=o.shared_at; n.shared_by=o.shared_by; } } else n.shared_by=null;
  if(!(Object.keys(patch).length===1&&'position' in patch)) n.updated_at=now();   // 080: moving a photo isn't changing it
  const ch={}; ['kind','title','issued_on','room','caption'].forEach(k=>{ if(!same(n[k]??null,o[k]??null)) ch[k]={from:o[k]??null,to:n[k]??null}; });
  if(!same(n.contact_id??null,o.contact_id??null)) ch.person={from:o.contact_id??null,to:n.contact_id??null};   // 063: "Same person" moved it
  const was=Object.assign({},o); Object.assign(o,n);
  if(Object.keys(ch).length) pdLog(o,'changed',ch);
  if(!was.archived_at&&o.archived_at) pdLog(o,'archived',{was_shared:!!was.shared_at});
  if(was.archived_at&&!o.archived_at) pdLog(o,'restored');
  if(!was.shared_at&&o.shared_at) pdLog(o,'shared');
  if(was.shared_at&&!o.shared_at&&!o.archived_at) pdLog(o,'unshared');
  return o; }
// table access: vendors see none of it; nobody removes a row or writes the record or the kind list
function repoTable(table,op,payload,rows,single){
  if(!isAgentMe()){ if(op==='select') return {data:single?undefined:[],error:single?{message:'not found'}:null}; throw new Error('new row violates row-level security policy for table "'+table+'"'); }
  if(table!=='property_documents'){ if(op!=='select') throw new Error('permission denied for table '+table); if(table==='repo_kinds') return {data:RKS().map((r,i)=>({kind:r[0],folder:r[1],position:i,shareable:!!r[2],exportable:!!r[3]})),error:null}; return null; }
  if(op==='delete') throw new Error(rows.some(r=>r.contact_id)?"A person's photos and documents are kept. Remove one with Remove, which archives it":'Items on a property file are kept. Remove one with Remove, which archives it');   // 063
  if(op==='insert'){ (Array.isArray(payload)?payload:[payload]).forEach(pdInsertRow); return null; }
  if(op==='update'){ rows.forEach(r=>pdUpdate(r,payload)); save(); return {data:rows,error:null}; }
  return null; }
// repo_party(): an owner on the property now (role owner, by user id or email), or a person on an agreement made in this round
// (created at or after cycle_at) that hasn't ended or been cancelled. Not contacts, not the pre-listing contact, not earlier rounds.
function repoParty(pid){ const me=S&&S.user; if(!me) return false; const p=PT().find(x=>x.id===pid); if(!p) return false; const em=(me.email||'').toLowerCase(), cyc=p.cycle_at||'';
  return PP().some(x=>x.property_id===pid&&(x.role||'owner')==='owner'&&(x.user_id===me.id||(x.email&&x.email.toLowerCase()===em)))
    ||(DB.agreements||[]).some(a=>a.property_id===pid&&!['ended','cancelled'].includes(a.status)&&(a.created_at||'')>=cyc&&(DB.agreement_people||[]).some(ap=>ap.agreement_id===a.id&&ap.user_id===me.id)); }
const repoSeen=d=>{ const p=PT().find(x=>x.id===d.property_id)||{}; return d.bucket===RB&&!!d.shared_at&&d.shared_at>=(p.cycle_at||'')&&!d.archived_at&&repoShareable(d.kind,d.source)&&repoParty(d.property_id); };
const repoCanRead=path=>PD().some(d=>(d.path===path||d.thumb_path===path)&&repoSeen(d));
// the repo-link edge function (fn/repo_link.ts): a signed-in caller, a file they may read, a link for 600 seconds
function repoLinkInvoke(o){ if(offline()) return Promise.resolve({data:null,error:{name:'FunctionsFetchError',message:'Failed to send a request to the Edge Function'}});
  if(!(S&&S.user)) return Promise.resolve({data:null,error:{name:'FunctionsHttpError',message:'Edge Function returned a non-2xx status code',status:401}});
  const b_=(o&&o.body)||{};
  // 037: a file in an appraisal sent to the vendor (appraisal_vendor_can_read, asked as the caller); the path checks of fn/repo_link_handler.ts
  if(b_.snapshot!==undefined){ const U='[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', RE={'appraisal-media':new RegExp('^appraisals/'+U+'/(comps/'+U+'|header|intro|site)/[A-Za-z0-9._-]{1,200}$'),'appraisal-video':new RegExp('^appraisals/'+U+'/(header|intro)/[A-Za-z0-9._-]{1,200}$'),'property-files':/^properties\/[0-9a-f-]{36}\/(docs|photos)\/[A-Za-z0-9._-]{1,200}$/};
    const fail=st=>Promise.resolve({data:null,error:{name:'FunctionsHttpError',message:'Edge Function returned a non-2xx status code',status:st}});
    if(!UUIDX.test(String(b_.snapshot||''))||!Object.prototype.hasOwnProperty.call(RE,b_.bucket)||!RE[b_.bucket].test(String(b_.path||''))) return fail(400);
    const s=APS().find(x=>x.id===b_.snapshot); if(!(s&&apReaderOk(s)&&s.paths.some(p=>p.bucket===b_.bucket&&p.path===b_.path))) return fail(403);
    try{ const l=JSON.parse(localStorage.getItem('apLinks')||'[]'); l.push(b_.bucket+':'+b_.path); localStorage.setItem('apLinks',JSON.stringify(l)); }catch(_){}
    const bl=(window.__repoBlobs||{})[b_.path]; return ok({url:bl?URL.createObjectURL(bl):PNG1,expires_in:600}); }
  const path=String(b_.path||''); if(!repoCanRead(path)) return Promise.resolve({data:null,error:{name:'FunctionsHttpError',message:'Edge Function returned a non-2xx status code',status:403}});
  const bl=(window.__repoBlobs||{})[path]; return ok({url:bl?URL.createObjectURL(bl):PNG1,expires_in:600}); }
function repoBucket(){ return {
  upload:(p,blob,o)=>{ logCall('up:'+p); if(offline()) return netFail(); if(!isAgentMe()) return bad('new row violates row-level security policy');
    const f=String(p).split('/'); if(!(f[0]==='library'||(['properties','people'].includes(f[0])&&['docs','photos'].includes(f[2])))) return bad('new row violates row-level security policy');   // 051: Tim's library folder too; 063: the people folder (repo_agent_add_person)
    if(SO()[p]) return Promise.resolve({data:null,error:{message:'The resource already exists',statusCode:'409'}});
    const mime=(o&&o.contentType)||blob.type; if(!STORED_MIME.includes(mime)) return bad('mime type '+mime+' is not supported');
    if(blob.size>26214400) return bad('The object exceeded the maximum allowed size');
    SO()[p]={size:blob.size,mime}; (window.__repoBlobs||={})[p]=blob; save(); return (mime==='application/pdf'?blobKeep(p,blob):Promise.resolve()).then(()=>({data:{path:p},error:null})); },
  // 051: a library version copied at Send into the property's own docs folder (Tim only)
  copy:(from,to)=>{ logCall('copy:property-files:'+to); if(offline()) return netFail(); if(!isAgentMe()) return bad('new row violates row-level security policy'); const f=String(to).split('/');
    if(!SO()[from]) return bad('Object not found'); if(f[0]!=='properties'||!['docs','photos'].includes(f[2])) return bad('new row violates row-level security policy');
    if(SO()[to]) return Promise.resolve({data:null,error:{message:'The resource already exists',statusCode:'409'}}); SO()[to]=Object.assign({},SO()[from]); const bl=(window.__repoBlobs||{})[from]; if(bl) window.__repoBlobs[to]=bl; save(); return ok({path:to}); },
  createSignedUrl:(p)=>{ if(offline()) return netFail(); if(!isAgentMe()) return bad('Object not found');   // vendors have no storage policy: they use repo-link if(!SO()[p]) return bad('Object not found');
    return noLink(p)?bad('Object not found'):ok({signedUrl:linkOf(p)}); },
  // 036: several at once, as the mockup listing's photos are read (Tim only; a missing one comes back with its error)
  createSignedUrls:(ps)=>{ if(offline()) return netFail(); if(!isAgentMe()) return ok((ps||[]).map(p=>({path:p,signedUrl:null,error:'Object not found'})));
    return ok((ps||[]).map(p=>!noLink(p)&&(SO()[p]||(DB.property_documents||[]).some(d=>d.path===p||d.thumb_path===p))?{path:p,signedUrl:linkOf(p),error:null}:{path:p,signedUrl:null,error:'Object not found'})); } }; }
function repoRpc(name,a){
  if(offline()) return netFail();
  const me=S&&S.user;
  if(name==='vendor_repo_list'){ if(!me) return bad('permission denied for function vendor_repo_list');
    return ok(PD().filter(d=>d.property_id===a.p_property&&repoSeen(d)).sort((x,y)=>x.folder!==y.folder?(x.folder<y.folder?-1:1):x.kind==='Photo'&&y.kind==='Photo'?homeSort(x,y):x.kind==='Photo'?-1:y.kind==='Photo'?1:(x.created_at<y.created_at?1:-1))   // 080: photos in the home's one order
      .map(d=>({id:d.id,kind:d.kind,folder:d.folder,title:d.title||null,name:d.name,issued_on:d.issued_on||null,mime_type:d.mime_type,size_bytes:d.size_bytes,path:d.path,thumb_path:d.thumb_path||null,room:d.room||null,caption:d.caption||null,taken_at:d.taken_at||null,created_at:d.created_at}))); }
  if(!isAgentMe()) return bad({agent_property_export:'Only Tim can export a property file',agent_repo_add:'Only Tim can add to a property file',agent_repo_add_person:"Only Tim can add to a person's file",agent_repo_share:'Only Tim can share from a property file',agent_repo_archive:'Only Tim can remove from a property file'}[name]||'Only Tim can change a property file');
  if(name==='agent_repo_add'){ const it=a.p_item||{}, k=it.key;
    if(localStorage.getItem('mockAuthFail')==='1') return bad('JWT expired');   // localStorage mockAuthFail = '1': the sign-in has run out, nothing is filed
    if(!/^[0-9a-f-]{36}$/i.test(k||'')) return bad('Each item needs its own key');
    const ex=PD().find(d=>d.client_key===k);
    if(ex){ if(ex.property_id!==a.p_property) return bad(ex.property_id?'That item is filed on another property':'That item is filed with a person'); return ok({id:ex.id,existing:true}); }   // 063: a key filed with a person (no property) is refused here too
    if(!PT().some(p=>p.id===a.p_property)) return bad('Property not found');
    const kd=rk(it.kind); if(!kd) return bad('Choose a kind from the list');
    const photo=kd.kind==='Photo', nm=String(it.name||'').replace(/[\x00-\x1f/\\]/g,'').slice(0,200); if(!nm) return bad('The item needs a file name');
    const base='properties/'+a.p_property+(photo?'/photos/':'/docs/');
    if(photo?it.path!==base+k+'.jpg':!new RegExp('^'+base.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')+k+'-[A-Za-z0-9._-]{1,120}$').test(it.path||'')) return bad(photo?'A photo is stored at its own key':'A document is stored at its own key');
    if(it.thumb_path&&it.thumb_path!==base+k+'.thumb.jpg') return bad('A preview is stored beside its item');
    if(!STORED_MIME.includes(it.mime_type)) return bad("That type of file isn't accepted");
    if(photo&&it.mime_type!=='image/jpeg') return bad('Photos are stored as JPEG');
    if(!(it.size_bytes>0&&it.size_bytes<=26214400)) return bad('Files can be up to 25 MB');
    if(!/^[0-9a-f]{64}$/.test(it.sha256||'')) return bad('The item needs its fingerprint');
    const obj=SO()[it.path]; if(!obj) return bad("The file hasn't arrived yet");
    if(obj.size!==it.size_bytes||obj.mime!==it.mime_type) return bad("The stored file doesn't match what the phone sent");
    if(it.thumb_path&&!(SO()[it.thumb_path]&&SO()[it.thumb_path].mime==='image/jpeg')) return bad("The preview hasn't arrived yet");
    if(it.inspection_id&&!PI().some(i=>i.id===it.inspection_id&&i.property_id===a.p_property)) return bad('That inspection is of another property');
    const t=s=>{ s=String(s??'').trim(); return s||null; };
    const d=pdInsertRow({id:uid(),property_id:a.p_property,kind:kd.kind,name:nm,title:(t(it.title)||'').slice(0,200)||null,path:it.path,thumb_path:it.thumb_path||null,bucket:RB,source:'uploaded',created_by:me.email,
      mime_type:it.mime_type,size_bytes:it.size_bytes,sha256:it.sha256,client_key:k,inspection_id:it.inspection_id||null,room:(t(it.room)||'').slice(0,60)||null,caption:(t(it.caption)||'').slice(0,1000)||null,
      issued_on:/^\d{4}-\d{2}-\d{2}$/.test(it.issued_on||'')?it.issued_on:null,taken_at:/^\d{4}-\d{2}-\d{2}T/.test(it.taken_at||'')?it.taken_at:null,width:it.width||null,height:it.height||null,read_result:null,created_at:now(),updated_at:now()});
    PD().push(d); pdLog(d,'added',{kind:d.kind,name:d.name,source:'uploaded',sha256:d.sha256,size_bytes:d.size_bytes}); save();
    const drop=+localStorage.getItem('mockDropReply')||0; if(drop>0){ localStorage.setItem('mockDropReply',String(drop-1)); return netFail(); }
    return ok({id:d.id,existing:false}); }
  // 063 agent_repo_add_person: the same checks as agent_repo_add, filed with a person under people/<person>/; the same key again is the
  // same row; a person joined to another record while the item waited on the phone: filed, then it follows them to the kept person
  if(name==='agent_repo_add_person'){ const it=a.p_item||{}, k=it.key;
    if(localStorage.getItem('mockAuthFail')==='1') return bad('JWT expired');
    if(!/^[0-9a-f-]{36}$/i.test(k||'')) return bad('Each item needs its own key');
    const ex=PD().find(d=>d.client_key===k);
    if(ex){ if(!ex.contact_id) return bad('That item is filed on a property'); if(ex.contact_id!==a.p_contact&&ex.contact_id!==personKept(a.p_contact)) return bad('That item is filed with another person'); return ok({id:ex.id,existing:true}); }
    const c=CT().find(x=>x.id===a.p_contact); if(!c) return bad('Person not found');
    const kd=rk(it.kind); if(!kd||!PERSON_KINDS.includes(kd.kind)) return bad("A person's file is a photo, a screenshot or a document");
    const photo=kd.kind==='Photo', nm=String(it.name||'').replace(/[\x00-\x1f/\\]/g,'').slice(0,200); if(!nm) return bad('The item needs a file name');
    const base='people/'+a.p_contact+(photo?'/photos/':'/docs/');
    if(photo?it.path!==base+k+'.jpg':!new RegExp('^'+base.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')+k+'-[A-Za-z0-9._-]{1,120}$').test(it.path||'')) return bad(photo?'A photo is stored at its own key':'A document is stored at its own key');
    if(it.thumb_path&&it.thumb_path!==base+k+'.thumb.jpg') return bad('A preview is stored beside its item');
    if(!STORED_MIME.includes(it.mime_type)) return bad("That type of file isn't accepted");
    if(photo&&it.mime_type!=='image/jpeg') return bad('Photos are stored as JPEG');
    if(!(it.size_bytes>0&&it.size_bytes<=26214400)) return bad('Files can be up to 25 MB');
    if(!/^[0-9a-f]{64}$/.test(it.sha256||'')) return bad('The item needs its fingerprint');
    const obj=SO()[it.path]; if(!obj) return bad("The file hasn't arrived yet");
    if(obj.size!==it.size_bytes||obj.mime!==it.mime_type) return bad("The stored file doesn't match what the phone sent");
    if(it.thumb_path&&!(SO()[it.thumb_path]&&SO()[it.thumb_path].mime==='image/jpeg')) return bad("The preview hasn't arrived yet");
    const t=s=>{ s=String(s??'').trim(); return s||null; };
    let d; try { d=pdInsertRow({id:uid(),property_id:null,contact_id:a.p_contact,kind:kd.kind,name:nm,title:(t(it.title)||'').slice(0,200)||null,path:it.path,thumb_path:it.thumb_path||null,bucket:RB,source:'uploaded',created_by:me.email,
      mime_type:it.mime_type,size_bytes:it.size_bytes,sha256:it.sha256,client_key:k,inspection_id:null,room:null,caption:(t(it.caption)||'').slice(0,1000)||null,
      issued_on:/^\d{4}-\d{2}-\d{2}$/.test(it.issued_on||'')?it.issued_on:null,taken_at:/^\d{4}-\d{2}-\d{2}T/.test(it.taken_at||'')?it.taken_at:null,width:it.width||null,height:it.height||null,read_result:null,created_at:now(),updated_at:now()}); } catch(e){ return bad(e.message); }
    PD().push(d); pdLog(d,'added',{kind:d.kind,name:d.name,source:'uploaded',sha256:d.sha256,size_bytes:d.size_bytes});
    const to=personKept(c.id); if(to!==c.id){ PERSON_JOIN=true; try { pdUpdate(d,{contact_id:to}); } finally { PERSON_JOIN=false; } }
    save();
    const drop=+localStorage.getItem('mockDropReply')||0; if(drop>0){ localStorage.setItem('mockDropReply',String(drop-1)); return netFail(); }
    return ok({id:d.id,existing:false}); }
  const d=a.p_id&&PD().find(x=>x.id===a.p_id);
  if(['agent_repo_set','agent_repo_share','agent_repo_archive'].includes(name)){ if(!d) return bad('Not found');
    try {
      if(name==='agent_repo_set'){ const p=a.p_patch||{}, patch={}; if('kind' in p){ if(!rk(p.kind)) return bad('Choose a kind from the list'); patch.kind=p.kind; }
        if('issued_on' in p){ if(p.issued_on&&!/^\d{4}-\d{2}-\d{2}$/.test(p.issued_on)) return bad('Check the date'); patch.issued_on=p.issued_on||null; }
        [['title',200],['room',60],['caption',1000]].forEach(([k,n])=>{ if(k in p){ const v=String(p[k]??'').trim(); patch[k]=v?v.slice(0,n):null; } });
        pdUpdate(d,patch); }
      if(name==='agent_repo_share'){ if(a.p_on&&d.bucket!==RB) return bad('Only a file added under Photos and documents can be shared'); pdUpdate(d,{shared_at:a.p_on?(d.shared_at||now()):null}); }
      if(name==='agent_repo_archive') pdUpdate(d,{archived_at:a.p_on?(d.archived_at||now()):null});
    } catch(e){ return bad(e.message); }
    save(); return ok(null); }
  if(name==='agent_property_export'){ const p=PT().find(x=>x.id===a.p_property); if(!p) return bad('Property not found');
    const DMAP={workDetail:'work_detail',wtDetail:'weathertightness_detail',methDetail:'meth_detail',defDetail:'defects_detail',hazOther:'hazards_other'};
    const ds=Object.assign({},p.disclosures||{}), withheld=[];
    if(!a.p_details) Object.keys(DMAP).forEach(k=>{ if(String(ds[k]??'').trim()) withheld.push('disclosures.'+DMAP[k]); delete ds[k]; });
    withheld.sort();
    const dsc=p.description||{}, strip=o=>{ const c={}; Object.entries(o).forEach(([k,v])=>{ if(v!=null) c[k]=v; }); return c; };
    const lm=String(dsc.pLand||'').match(/^\s*(\d+(?:\.\d+)?)\s*(m2|m²|sqm|square metres)?\s*$/);
    const recs=Object.entries(p.found||{}).filter(([,v])=>isObj(v)).sort((x,y)=>x[0]<y[0]?-1:1).map(([k,v])=>strip({key:k,label:v.label,value:v.value,display:v.display,note:v.note,source:v.source,source_name:v.source_name,source_url:v.source_url,as_of:v.as_of,as_of_label:v.as_of_label,fetched_at:v.fetched_at}));
    const prov={}; Object.entries(p.provenance||{}).filter(([,v])=>isObj(v)).forEach(([k,v])=>{ prov[k]=strip({from:v.from,source:v.source,source_name:v.source_name,as_of:v.as_of,as_of_label:v.as_of_label}); });
    const mine=PD().filter(x=>x.property_id===p.id);
    const items=mine.filter(x=>!x.archived_at&&x.source!=='generated'&&(rk(x.kind)||{}).exportable&&x.sha256&&x.size_bytes&&x.mime_type)
      .sort((x,y)=>rk(x.kind).position-rk(y.kind).position||(x.created_at<y.created_at?-1:1))
      .map(x=>strip({id:x.id,kind:x.kind,folder:rk(x.kind).folder,title:x.title||x.name,file_name:x.name,date:x.issued_on||nzDay(x.taken_at||x.created_at),issued_on:x.issued_on||null,taken_at:x.taken_at||null,added_at:x.created_at,
        size_bytes:x.size_bytes,sha256:x.sha256,mime_type:x.mime_type,room:x.room||null,caption:x.caption||null,width:x.width||null,height:x.height||null,origin:x.source,shared_with_vendors:!!x.shared_at}));
    const live=mine.filter(x=>!x.archived_at);
    const out={schema:'mre.property/1',exported_at:new Date().toISOString().replace(/\.\d{3}Z$/,'Z'),source:{system:'dunnerstunner onboarding',agency:'McGuire Real Estate Limited'},
      property:strip({ref:p.id,address:p.address,title_ref:p.title_ref||null,legal_description:p.legal_description||null,land_area_m2:lm?+lm[1]:null,
        description:strip({type:dsc.pType,year_built:dsc.pYear,bedrooms:dsc.pBed,bathrooms:dsc.pBath,floor_area:dsc.pFloor,land_area:dsc.pLand,construction:dsc.pBuild,parking:dsc.pPark,heating:dsc.pHeat,chattels:dsc.chattels,other_chattels:dsc.chatOther}),
        disclosures:strip({work:ds.work,work_detail:ds.workDetail,weathertightness:ds.wt,weathertightness_detail:ds.wtDetail,meth:ds.meth,meth_detail:ds.methDetail,defects:ds.def,defects_detail:ds.defDetail,hazards:ds.hazards,hazards_other:ds.hazOther}),
        provenance:prov}),
      public_records:recs, items,
      left_out:{agency_papers:live.filter(x=>x.source==='generated'||(rk(x.kind)||{}).folder==='agency').length,removed:mine.filter(x=>x.archived_at).length,
        not_sorted:live.filter(x=>x.source!=='generated'&&!rk(x.kind)).length,missing_details:live.filter(x=>x.source!=='generated'&&(rk(x.kind)||{}).exportable&&!(x.sha256&&x.size_bytes&&x.mime_type)).length,withheld}};
    PDE().push({id:PDE().length+1,property_id:p.id,document_id:null,at:now(),actor:me.email,kind:'exported',detail:{schema:'mre.property/1',items:items.length,public_records:recs.length}}); save();
    return ok(out); }
  return bad('unknown rpc '+name); }
// ── drafting offers onto the REINZ blank (mirrors migrations/019_offer_drafting.sql and fn/offer_draft_handler.ts) ──
// Tim only; vendors and anyone not signed in see nothing; nobody writes these tables directly; nothing made is ever changed. The
// offer-draft edge function answers from the pages it is sent: a line saying a buyer acknowledges something becomes an "ack"
// proposal, "Witnessed" a "sign" one, a page that mentions a LIM a note. localStorage draftAiMode = 'off' | 'fail', and
// lawyerMode = 'off' | 'no_search' | 'none' | 'reception' change its answers. No model is ever called.
const DRAFT_RPCS=['agent_blank_add','agent_blank_map_save','agent_offer_term','agent_draft_add','agent_draft_approve','agent_lawyer_use'];
const EDITIONS_OK=['Eleventh Edition 2022 (4)'];
const OTERMS=()=>{ DB.offer_terms||=[]; if(!DB.offer_terms.length) [
  ['deposit_nzret','Deposit held by NZ Real Estate Trust (printed clause 21.2)','printed','21.2',null,{when:{kiwisaver:false},strike_when_unused:false},10],
  ['deposit_kiwisaver',"Whole deposit to the vendor's lawyer's trust account when KiwiSaver funds it (printed clause 21.3)",'printed','21.3',null,{when:{kiwisaver:true},strike_when_unused:false},11],
  ['lawyer_approval',"Lawyer's approval (printed clause 22.0): struck through when not chosen",'printed','22.0',null,{when:{condition:'lawyer'},strike_when_unused:true},12],
  ['electrical','Electrical report','further_term',null,'electrical',{when:{condition:'electrical'}},20],['technical','Specified technical report','further_term',null,'technical',{when:{condition:'technical'}},21],
  ['sale','Sale of another property','further_term',null,'sale',{when:{condition:'sale'}},22],['sdd','Specified Due Diligence','further_term',null,'sdd',{when:{condition:'sdd'}},23],
  ['custom',"The buyer's own condition (only once you tick its wording)",'further_term',null,'custom',{when:{condition:'custom'}},24],['chattels','Chattels to add or leave out','further_term',null,null,{when:{chattels:true},where:'schedule'},30]
].forEach(([key,title,kind,clause,wf,rule,position])=>DB.offer_terms.push({key,title,kind,clause,wording:null,wording_from:wf,rule,position,active:true,updated_by:null,updated_at:now()})); return DB.offer_terms; };
const PLACE_KINDS=['text','area','date','yesno','strike','block','signature','initial','witness','name','ack','never'];
function draftRpc(name,a,me){ if(!me||!AGENTS.includes(me.email)) return bad('Only Tim can do this');
  const OB=()=>(DB.offer_blanks||=[]), OBM=()=>(DB.offer_blank_maps||=[]), OD=()=>(DB.offer_drafts||=[]), ODA=()=>(DB.offer_draft_approvals||=[]), OLL=()=>(DB.offer_lawyer_lookups||=[]);
  const ev=(pid,oid,kind,detail)=>OE().push({id:OE().length+1,property_id:pid,offer_id:oid||null,at:now(),actor:me.email,kind,detail:detail||{}});
  if(name==='agent_blank_add'){ const d=PD().find(x=>x.id===a.p_document); if(!d) return bad("That file isn't on a property file");
    if(d.kind!=='REINZ agreement blank'||d.bucket!==RB||d.mime_type!=='application/pdf') return bad('Only a PDF filed as an agreement blank can be used'); if(d.archived_at) return bad('That file has been removed');
    const ex=OB().find(b=>b.document_id===d.id); if(ex) return ok({id:ex.id,existing:true,edition_checked:ex.edition_checked});
    if(!(DB.offer_file_hashes||[]).some(h=>h.path===d.path&&h.sha256===d.sha256&&h.size_bytes===d.size_bytes)) return bad("The file's fingerprint hasn't been confirmed by the server yet. Try again");
    if(!(a.p_pages>=1&&a.p_pages<=400)) return bad('Please check the page count');
    if(!Array.isArray(a.p_sizes)||a.p_sizes.length!==a.p_pages||a.p_sizes.some(s=>!Array.isArray(s)||s.length!==2||!(s[0]>=50&&s[0]<=5000)||!(s[1]>=50&&s[1]<=5000))) return bad('Please check the page sizes');
    const ed=String(a.p_edition||'').trim().slice(0,80)||null; const b={id:uid(),property_id:d.property_id,document_id:d.id,sha256:d.sha256,size_bytes:d.size_bytes,file_name:d.name,pages:a.p_pages,sizes:a.p_sizes,edition:ed,edition_checked:EDITIONS_OK.includes(ed),created_by:me.email,created_at:now()};
    OB().push(b); ev(b.property_id,null,'blank_loaded',{blank_id:b.id,sha256:b.sha256,edition:ed,edition_checked:b.edition_checked,pages:b.pages}); return ok({id:b.id,existing:false,edition_checked:b.edition_checked}); }
  if(name==='agent_blank_map_save'){ const b=OB().find(x=>x.id===a.p_blank); if(!b) return bad('No such blank'); if(!b.edition_checked) return bad("This edition of the agreement hasn't been checked yet, so it can't be mapped or drafted on");
    const pl=a.p_places||[]; if(!Array.isArray(pl)||pl.length>400) return bad('Please check the places');
    for(const x of pl){ const sz=b.sizes[(x.page|0)-1]; if(!/^[A-Za-z0-9_.:-]{1,60}$/.test(x.id||'')||!/^[a-z][a-z0-9_]{0,40}$/.test(x.key||'')||!PLACE_KINDS.includes(x.kind)||!sz||!(x.x>=-1&&x.x<=sz[0]+1&&x.y>=-1&&x.y<=sz[1]+1&&x.w>=0&&x.w<=sz[0]+1&&x.h>=0&&x.h<=sz[1]+1)) return bad("One of the places doesn't sit on a page of this blank"); }
    if(new Set(pl.map(x=>x.id)).size!==pl.length) return bad('Two places have the same id');
    if(!Array.isArray(a.p_chattels||[])||(a.p_chattels||[]).length>60) return bad('Up to 60 chattels');
    const ch=(a.p_chattels||[]).map(x=>String(x??'').trim()).filter(Boolean); if(ch.some(x=>x.length>200)) return bad('Please shorten each chattel: 200 characters at most');
    const v=OBM().filter(m=>m.blank_id===b.id).reduce((m,x)=>Math.max(m,x.version),0)+1; const m={id:uid(),blank_id:b.id,version:v,places:JSON.parse(JSON.stringify(pl)),proposals:a.p_proposals||[],chattels:ch,notes:a.p_notes||[],missing:a.p_missing||[],approved:!!a.p_approve,created_by:me.email,created_at:now()};
    OBM().push(m); const pr=m.proposals; ev(b.property_id,null,m.approved?'map_approved':'map_saved',{blank_id:b.id,sha256:b.sha256,map_id:m.id,version:v,places:pl.length,ai_kept:pr.filter(x=>['kept','moved'].includes(x.decision)).length,ai_deleted:pr.filter(x=>x.decision==='deleted').length});
    if(m.approved&&ch.length) offerRpc('agent_offer_chattels',{p_property:b.property_id,p_items:ch},me);
    return ok({id:m.id,version:v,approved:m.approved}); }
  if(name==='agent_offer_term'){ const k=a.p_key; if(!/^[a-z][a-z0-9_]{1,40}$/.test(k||'')) return bad('A key is lower-case letters, digits and underscores'); const r=a.p_rule||{};
    if(Object.keys(r.when||{}).some(x=>!['always','kiwisaver','condition','no_condition','lawyer_approval','gst_registered','entity','nominee','chattels','settlement'].includes(x))) return bad("That rule uses something the drafting doesn't know");
    const w=String(a.p_wording||'').trim()||null; if(w&&w.length>4000) return bad('That wording is too long (4,000 characters at most)'); const T=OTERMS(), o=T.find(x=>x.key===k), before=o?JSON.parse(JSON.stringify(o)):null;
    if(!o){ const ti=String(a.p_title||'').trim(); if(!ti) return bad('Give the clause a title'); T.push({key:k,title:ti.slice(0,200),kind:'further_term',clause:null,wording:w,wording_from:null,rule:r,position:a.p_position??100,active:a.p_active!==false,updated_by:me.email,updated_at:now()}); }
    else { if(o.wording_from&&w) return bad("This clause's wording is kept with your condition wording (Offers tile, Link and settings)"); if(o.kind==='printed'&&w) return bad('A printed clause is referred to by its number; it has no wording here');
      Object.assign(o,{title:String(a.p_title||'').trim()||o.title,wording:o.kind==='printed'||o.wording_from?null:w,rule:r,position:a.p_position??o.position,active:a.p_active??o.active,updated_by:me.email,updated_at:now()}); }
    (DB.offer_term_changes||=[]).push({id:DB.offer_term_changes.length+1,key:k,before,after:JSON.parse(JSON.stringify(T.find(x=>x.key===k))),actor:me.email,at:now()}); return ok(null); }
  if(name==='agent_draft_add'){ const o=PO().find(x=>x.id===a.p_offer&&x.source!=='manual'); if(!o||!o.details) return bad('No such offer'); const m=OBM().find(x=>x.id===a.p_map); if(!m) return bad('No such map'); if(!m.approved) return bad('Approve the places on the blank first');
    const b=OB().find(x=>x.id===m.blank_id); if(b.property_id!==o.property_id) return bad('That blank is for another property'); if(!b.edition_checked) return bad("This edition of the agreement hasn't been checked yet");
    const newest=OBM().filter(x=>x.blank_id===b.id&&x.approved).sort((x,y)=>y.version-x.version)[0]; if(newest.id!==m.id) return bad('A newer version of the places on this blank has been approved. Draft again');
    if(!/^[0-9a-f]{64}$/.test(a.p_sha256||'')) return bad('The draft needs its fingerprint'); if(a.p_sha256===b.sha256) return bad('That is the blank itself, not a draft');
    if(!new RegExp('^properties/'+o.property_id+'/docs/offer-draft-'+o.id+'-[0-9]{1,4}-[0-9a-f]{12}\\.pdf$').test(a.p_path||'')) return bad('A draft is stored at its own place');
    const obj=SO()[a.p_path]; if(!obj) return bad("The draft hasn't arrived yet"); if(obj.size!==a.p_size||obj.mime!=='application/pdf') return bad("The stored draft doesn't match");
    if(!(DB.offer_file_hashes||[]).some(h=>h.path===a.p_path&&h.sha256===a.p_sha256&&h.size_bytes===a.p_size)) return bad("The draft's fingerprint hasn't been confirmed by the server yet. Try again");
    if(!draftEditsOk(a.p_edits||{},b.sizes)) return bad("One of your changes on the review screen couldn't be kept: a mark or moved place off the page, too many terms, or text too long. Check them and draft again");   // migration 021
    const n=OD().filter(x=>x.offer_id===o.id).reduce((m_,x)=>Math.max(m_,x.number),0)+1;
    const d={id:uid(),offer_id:o.id,property_id:o.property_id,number:n,blank_id:b.id,blank_sha256:b.sha256,map_id:m.id,details:JSON.parse(JSON.stringify(o.details)),edits:a.p_edits||{},placed:a.p_placed||[],needs:a.p_needs||[],path:a.p_path,sha256:a.p_sha256,size_bytes:a.p_size,note:(a.p_note||'').trim()||null,created_by:me.email,created_at:now()};
    OD().push(d); ev(o.property_id,o.id,'drafted',{draft_id:d.id,number:n,sha256:d.sha256,blank_sha256:b.sha256,map_version:m.version,needs:d.needs.length,note:d.note}); return ok({id:d.id,number:n}); }
  if(name==='agent_draft_approve'){ const d=OD().find(x=>x.id===a.p_draft); if(!d) return bad('No such draft'); if(a.p_sha256!==d.sha256) return bad("That isn't the draft on your screen. Open it again");
    if(ODA().some(x=>x.draft_id===d.id)) return ok({ok:true,existing:true});
    if(d.number!==Math.max(...OD().filter(x=>x.offer_id===d.offer_id).map(x=>x.number))) return bad('There is a newer draft of this offer. Approve that one');
    if(!same((PO().find(x=>x.id===d.offer_id)||{}).details,d.details)) return bad('The offer has changed since this draft. Re-draft it first');
    const m=OBM().find(x=>x.id===d.map_id), b=OB().find(x=>x.id===d.blank_id);
    if(OBM().some(x=>x.blank_id===b.id&&x.approved&&x.version>m.version)) return bad('The places on the blank have been approved again since this draft. Re-draft it first');
    if(OB().some(x=>x.property_id===b.property_id&&x.edition_checked&&x.created_at>b.created_at)) return bad('A newer agreement blank has been loaded since this draft. Approve its places and re-draft first');
    const ck=Array.isArray(a.p_checked)?a.p_checked:[];
    if(d.needs.some(x=>x.blocking===true&&!(x.ackable===true&&ck.includes(x.id)))) return bad('Some places still need you. Fill them in and draft again');
    ODA().push({id:ODA().length+1,draft_id:d.id,sha256:d.sha256,approved_by:me.email,approved_at:now(),checked:ck}); ev(d.property_id,d.offer_id,'draft_approved',{draft_id:d.id,number:d.number,sha256:d.sha256,blank_sha256:d.blank_sha256,checked:ck}); return ok({ok:true,existing:false}); }
  if(name==='agent_lawyer_use'){ const l=OLL().find(x=>x.id===a.p_lookup); if(!l||!l.ok) return bad('No such lookup'); const o=PO().find(x=>x.id===l.offer_id); if(!o) return bad('No such offer');
    if(!Array.isArray(a.p_keys)||!a.p_keys.length) return bad('Tick at least one'); const law=Object.assign({},o.details.lawyer||{}), used=[];
    for(const k of a.p_keys){ const v=((l.result||{}).values||[]).find(x=>x.id===k); if(!v) return bad("That value isn't in the lookup"); if(!['email','phone'].includes(v.field)) return bad("Only the lawyer's email and phone are used"); law[v.field]=v.field==='email'?v.value.toLowerCase():v.value; used.push({field:v.field,value:v.value,kind:v.kind,source_url:v.source_url}); }
    if(l.firm&&!law.firm) law.firm=l.firm; if(l.person&&!law.person) law.person=l.person; const before=o.details; o.details=Object.assign({},o.details,{lawyer:law}); o.updated_at=now();
    ev(o.property_id,o.id,'corrected',{note:"Lawyer's contact details from the lookup, ticked by Tim",before,after:o.details,lookup:l.id,used}); return ok(law); }
  return bad('unknown rpc '+name); }
// migration 021: offer_draft_edits_ok, what Tim did on the review screen (marks and moved places on the blank's own pages, and the shape of the rest)
const canonJ=x=>Array.isArray(x)?x.map(canonJ):x&&typeof x==='object'?Object.keys(x).sort().reduce((m,k)=>{ if(x[k]!==undefined) m[k]=canonJ(x[k]); return m; },{}):x;
function draftEditsOk(e,sizes){ const num=(v,lo,hi)=>typeof v==='number'&&isFinite(v)&&v>=lo&&v<=hi;
  const box=(v,min)=>{ if(!v||typeof v!=='object'||!Number.isInteger(v.page)||v.page<1||v.page>sizes.length) return false; const [w,h]=sizes[v.page-1]; return num(v.x,-1,w+1)&&num(v.y,-1,h+1)&&num(v.w,min,w+1)&&num(v.h,min,h+1)&&v.x+v.w<=w+1&&v.y+v.h<=h+1; };
  if(!e||typeof e!=='object'||Array.isArray(e)||JSON.stringify(e).length>200000) return false; e=JSON.parse(JSON.stringify(e));
  if('marks' in e){ if(!Array.isArray(e.marks)||e.marks.length>100) return false; for(const m of e.marks){ if(!/^[A-Za-z0-9_-]{1,40}$/.test(String(m&&m.id||''))||!['initials','signature','strike','text','highlight'].includes(m.type)) return false; if(m.who!=null&&!['purchasers','vendors','both'].includes(m.who)) return false; if(String(m.text||'').length>500||!box(m,8)) return false; } }
  if('moves' in e){ if(!e.moves||typeof e.moves!=='object'||Array.isArray(e.moves)||Object.keys(e.moves).length>200) return false; for(const [k,v] of Object.entries(e.moves)){ if(!/^[A-Za-z0-9_.:-]{1,80}$/.test(k)||!v||!box(v.from,0)||!box(v.to,4)||v.from.page!==v.to.page) return false; } }
  if('added_terms' in e){ if(!Array.isArray(e.added_terms)||e.added_terms.length>30) return false; if(!e.added_terms.every(x=>x&&/^[A-Za-z0-9_]{1,80}$/.test(String(x.id||''))&&/^[a-z][a-z0-9_]{0,40}$/.test(String(x.key||'')))) return false; }
  if('term_order' in e&&(!Array.isArray(e.term_order)||e.term_order.length>120||!e.term_order.every(x=>typeof x==='string'&&/^[A-Za-z0-9_]{1,80}$/.test(x)))) return false;
  if('extra_terms' in e){ if(!Array.isArray(e.extra_terms)||e.extra_terms.length>60) return false; for(const x of e.extra_terms){ if(typeof x==='string'){ if(x.length>4000) return false; continue; }
    if(!x||typeof x!=='object'||Array.isArray(x)||!/^[A-Za-z0-9_]{1,80}$/.test(String(x.id||''))||typeof x.title!=='string'||x.title.length>200||typeof x.text!=='string'||x.text.length>4000) return false;
    if('ai' in x&&typeof x.ai!=='boolean') return false; if(Object.keys(x).some(k=>!['id','title','text','ai'].includes(k))) return false; } }
  if('items' in e){ if(!e.items||typeof e.items!=='object'||Array.isArray(e.items)||Object.keys(e.items).length>300) return false; for(const [k,v] of Object.entries(e.items)) if(!/^[A-Za-z0-9_.:-]{1,80}$/.test(k)||typeof v!=='string'||v.length>4000) return false; }
  if(e.custom_wording!=null&&(typeof e.custom_wording!=='string'||e.custom_wording.length>4000)) return false;
  if('retired_numbers' in e&&(!Array.isArray(e.retired_numbers)||e.retired_numbers.length>120||!e.retired_numbers.every(n=>num(n,1,999)))) return false;
  if('term_timing' in e){ if(!e.term_timing||typeof e.term_timing!=='object'||Array.isArray(e.term_timing)) return false; for(const [k,x] of Object.entries(e.term_timing)){ if(!/^[A-Za-z0-9_]{1,80}$/.test(k)||!x||typeof x!=='object') return false; if(x.days!=null&&!num(x.days,1,250)) return false; if(x.date!=null&&!/^\d{4}-\d{2}-\d{2}$/.test(String(x.date))) return false; if(x.after!=null&&!/^[a-z_]{1,20}$/.test(String(x.after))) return false; } }
  return true; }
function draftInvoke(o){ const b=(o&&o.body)||{}; const me=S&&S.user; const res=(data,status)=>status&&status>=400?Promise.resolve({data:null,error:{message:String(status),context:{json:async()=>data}}}):ok(data);
  const calls=JSON.parse(localStorage.getItem('draftCalls')||'[]'); calls.push(b.action); localStorage.setItem('draftCalls',JSON.stringify(calls));
  if(!me) return res({error:'Sign in first'},401); if(!AGENTS.includes(me.email)) return res({error:'Only Tim can do this'},403);
  const ai=row=>(DB.ai_calls||=[]).push(Object.assign({id:(DB.ai_calls.length+1),at:now(),model:'claude-haiku-5-5',agent:me.email},row));
  if(b.action==='confirm_file'){ const pth=String(b.path||''); if(!/^properties\/[0-9A-Za-z-]+\/docs\/[A-Za-z0-9._-]{1,200}$/.test(pth)) return res({error:'Bad request'},400);
    const bl=(window.__repoBlobs||{})[pth]; if(!bl) return res({ok:false,error:"The file isn't in storage yet. Try again."},404);
    return bl.arrayBuffer().then(buf=>crypto.subtle.digest('SHA-256',buf).then(h=>{ const sha=Array.from(new Uint8Array(h),x=>x.toString(16).padStart(2,'0')).join(''); const H=(DB.offer_file_hashes||=[]); const ex=H.find(x=>x.path===pth);
      if(ex&&(ex.sha256!==sha||ex.size_bytes!==buf.byteLength)) return {data:null,error:{message:'409',context:{json:async()=>({ok:false,error:"The file's fingerprint couldn't be recorded."})}}};
      if(!ex) H.push({path:pth,sha256:sha,size_bytes:buf.byteLength,confirmed_by:me.email,confirmed_at:now()}); save(); return {data:{ok:true,sha256:sha,size:buf.byteLength},error:null}; })); }
  // Tim's clause writer (fn/offer_draft_handler.ts write_clause): the daily cap from ai_calls, logged as Sonnet, {timing} for a condition.
  // localStorage clauseAiMode = 'off' | 'fail' | 'unsuitable' | 'plain' (not a condition) changes the answer.
  if(b.action==='write_clause'){ const m=localStorage.getItem('clauseAiMode'); const t=String(b.text||'').trim();
    if(t.length<10||t.length>3000) return res({ok:false,error:t.length<10?'Describe the clause in a few more words.':'Please keep the description under 3000 characters.'},400);
    if(m==='off') return ok({ok:false,reason:'off',message:"The clause writer isn't switched on yet."});
    const today=new Date().toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'}), used=(DB.ai_calls||[]).filter(x=>x.purpose==='offer clause draft'&&new Date(x.at).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'})===today).length;
    if(used>=OSET().ai_daily_cap) return ok({ok:false,reason:'cap',message:"Today's AI help limit has been reached. It starts again tomorrow, or you can change the limit in the offer settings."});
    ai({purpose:'offer clause draft',model:'claude-sonnet-5-5',ok:m!=='fail'}); save();
    if(m==='fail') return ok({ok:false,reason:'failed',message:"The AI didn't answer. Try again in a minute."});
    if(m==='unsuitable') return ok({ok:false,reason:'unsuitable',message:"That doesn't look like a clause for this agreement."});
    const words=t.replace(/[<>]/g,'').slice(0,160);
    if(m==='plain') return ok({ok:true,draft:true,title:'Your clause',wording:'The Vendor shall '+words+'.',summary:'As you described.',is_condition:false});
    return ok({ok:true,draft:true,title:'Your clause',wording:'This agreement is conditional upon '+words+'. This condition is to be satisfied or waived {timing}.',summary:'As you described, by the time you choose.',is_condition:true}); }
  if(b.action==='read_pack'){ const m=localStorage.getItem('draftAiMode'); if(m==='off') return ok({ok:false,reason:'off',message:"Document reading isn't switched on yet."});
    if(!Array.isArray(b.pages)||!b.pages.length||b.pages.length>8) return res({error:'Send 1 to 8 pages at a time'},400);
    ai({purpose:'agreement pack read',ok:m!=='fail'}); if(m==='fail'){ save(); return ok({ok:false,reason:'failed',message:"The AI didn't answer. Try again in a minute."}); }
    const places=[], notes=[], chattels=[];
    b.pages.forEach(pg=>{ (pg.lines||[]).forEach(l=>{ if(/acknowledges/i.test(l.t)) places.push({page:pg.page,line:l.i,kind:'ack',reason:'The buyer acknowledges something here.'}); if(/^Witnessed/i.test(l.t)) places.push({page:pg.page,line:l.i,kind:'sign',reason:'A witness signs here.'}); });
      if((pg.lines||[]).some(l=>/inserted LIM/i.test(l.t))) notes.push({page:pg.page,text:'A LIM page is inserted into the pack.'}); if((pg.lines||[]).some(l=>/^SCHEDULE 2/.test(l.t))) chattels.push({name:'Spa pool',qty:null,included:true,page:pg.page}); });
    (DB.offer_blank_reads||=[]).push({id:(DB.offer_blank_reads.length+1),blank_id:b.blank_id,pages:b.pages.map(p=>p.page),model:'claude-haiku-5-5',ok:true,result:{places,notes,chattels},created_by:me.email,created_at:now()}); save();
    return ok({ok:true,read_id:DB.offer_blank_reads.length,places,notes,chattels}); }
  if(b.action==='lawyer_lookup'){ const m=localStorage.getItem('lawyerMode'); const q=encodeURIComponent([b.person,b.firm,'lawyer New Zealand contact'].filter(Boolean).join(' '));
    const manual=[{label:'Search the web',url:'https://www.google.com/search?q='+q},{label:'NZ Law Society: find a lawyer',url:'https://www.lawsociety.org.nz/for-the-public/find-a-lawyer/'},{label:'NZ Law Society register',url:'https://www.lawsociety.org.nz/registry-lookup/'}];
    if(m==='off') return ok({ok:false,reason:'off',message:"The lookup isn't switched on yet. Use the links to look the lawyer up yourself.",manual});
    ai({purpose:'lawyer contact lookup',ok:m!=='no_search'});
    if(m==='no_search'){ save(); return ok({ok:false,reason:'no_search',message:"Web search isn't switched on for the AI account. Use the links to look the lawyer up yourself.",manual}); }
    const values=m==='none'?[]:m==='reception'?[{id:'v1',field:'phone',kind:'reception',value:'03 477 0000',source_url:'https://synthlaw.example/contact',source_title:'Contact us'}]
      :[{id:'v1',field:'email',kind:'email',value:'pat@synthlaw.example',source_url:'https://synthlaw.example/people/pat',source_title:'Pat Solicitor'},{id:'v2',field:'phone',kind:'direct',value:'03 477 1234',source_url:'https://synthlaw.example/people/pat',source_title:'Pat Solicitor'}];
    const l={id:((DB.offer_lawyer_lookups||=[]).length+1),offer_id:b.offer_id,firm:b.firm,person:b.person,model:'claude-haiku-5-5',ok:true,result:{values,manual,fallback:m==='reception'},created_by:me.email,created_at:now()}; DB.offer_lawyer_lookups.push(l); save();
    return ok({ok:true,lookup_id:l.id,values,fallback:m==='reception',dropped:0,manual}); }
  return res({error:'Bad request'},400); }
// ── purchaser signing (mirrors migrations/023_offer_signing.sql and fn/offer_sign_handler.ts) ──
// Tim only for the tables; nobody writes them directly; vendors and anyone not signed in see nothing; offer_signers can't be read with
// select('*') or for the link's fingerprints (column privileges). offer_events carry the hash chain, made as each is written. The
// offer-sign edge function: purchasers by their own link (token, then the emailed code's session), Tim's send and lock. No email is
// ever sent: each is kept in email_log (mock: true) and in localStorage mockSignMail ({kind, to, code?, link?}) for the tests to read.
// localStorage mockMailFail = an address: email to it fails.
const SIGN_TABLES=['offer_signings','offer_signers','offer_sign_taps','offer_sign_receipts','offer_sign_marks','offer_sign_reviews','offer_sign_asks','offer_rounds','offer_documents','offer_agreements','offer_mail_drafts','offer_mail_log','offer_holds','offer_requests','offer_deposit_holders','offer_sign_undos','offer_sign_redraws','offer_confirm_holds','offer_sign_taps_live','offer_sign_marks_live','offer_sign_reviews_live'];
const SIGN_RPCS=['agent_signing_undo','agent_signing_revert_round','agent_offer_revert_sealed','agent_offer_confirm_hold','agent_offer_confirm_held','agent_offer_confirm_hold_discard','agent_offer_freeze','agent_offer_unfreeze','agent_offer_withdraw_now','agent_offer_request_carry_on','agent_offer_deposit_holder','agent_mail_draft_unstick','agent_mail_draft_add','agent_mail_draft_edit','agent_mail_draft_review','agent_mail_draft_void','agent_signing_turn_ok','agent_signing_cancel','agent_signing_release','agent_signing_start','agent_signing_consent','agent_signing_receipt','agent_signing_marks','agent_signing_tap','agent_signing_finish','agent_signing_mark','agent_signing_review','agent_offer_chain_check','agent_round_present','agent_round_change','agent_offer_layers','agent_document_close','agent_negotiation_withdraw','agent_offer_negotiation_setting','agent_offer_link_changes_default','agent_signing_release_edited','agent_round_present_edited','agent_signing_finish_checked'];
const OSG=()=>(DB.offer_signings||=[]), OSR=()=>(DB.offer_signers||=[]), OST=()=>(DB.offer_sign_taps||=[]), OSC=()=>(DB.offer_sign_receipts||=[]), OSM=()=>(DB.offer_sign_marks||=[]), OSV=()=>(DB.offer_sign_reviews||=[]), OSA=()=>(DB.offer_sign_asks||=[]), ORN=()=>(DB.offer_rounds||=[]);
const shaS=t=>window.SIGN.sha256Hex(String(t));
// 026 (Offers fixes 3): undone work is kept. A tap or change is never changed or removed; undoing one adds an offer_sign_undos row, and a
// place tapped again adds a 'redo' row. What stands is read through the views (offer_sign_taps_live, _marks_live, _reviews_live). A
// signature drawn again once every tap is undone is an offer_sign_redraws row; the newest is used (offer_sign_ink). Confirm held while frozen:
// offer_confirm_holds.
const OSU=()=>(DB.offer_sign_undos||=[]), OSD=()=>(DB.offer_sign_redraws||=[]), OCH=()=>(DB.offer_confirm_holds||=[]);
const tapLast=t=>OSU().filter(u=>u.tap_id===t.id).sort((a,b)=>b.id-a.id)[0];
const tapLive=t=>{ const u=tapLast(t); return !u||u.action==='redo'; };
const liveTaps=()=>OST().filter(tapLive).map(t=>{ const u=tapLast(t); return Object.assign({},t,{at:u?u.at:t.at}); });
const markLive=m=>!OSU().some(u=>u.mark_id===m.id);
const liveMarks=()=>OSM().filter(markLive);
const reviewLive=r=>!(r.marks||[]).length||(r.marks||[]).some(k=>!OSU().some(u=>u.mark_id===k));
const liveReviews=()=>OSV().filter(reviewLive);
const LIVE_VIEWS={offer_sign_taps_live:liveTaps,offer_sign_marks_live:()=>liveMarks().map(m=>Object.assign({},m)),offer_sign_reviews_live:()=>liveReviews().map(r=>Object.assign({},r))};
const idCheckedAt=s=>{ const e=OE().filter(x=>x.kind==='sign_id_checked'&&(x.detail||{}).signer_id===s.id).pop(); return e?e.at:null; };
const noIdAt=s=>{ const e=OE().filter(x=>x.kind==='sign_no_id_check'&&(x.detail||{}).signer_id===s.id).pop(); return e?e.at:null; };
const sgInk=s=>{ const r=OSD().filter(x=>x.signer_id===s.id).sort((a,b)=>b.id-a.id)[0]; return r?{sig_png:r.sig_png,init_png:r.init_png,redrawn_at:r.at}:{sig_png:s.sig_png,init_png:s.init_png,redrawn_at:null}; };
// has a freeze on the offer been lifted since this round was released (offer_revert_offered: from the offer's timeline, in order)
function revertOffered(g){ const ev=OE().filter(e=>e.offer_id===g.offer_id), rel=ev.filter(e=>['sign_released','round_presented'].includes(e.kind)&&(e.detail||{}).signing_id===g.id).map(e=>e.seq).sort((a,b)=>b-a)[0];
  return rel!=null&&ev.some(e=>e.kind==='offer_unfrozen'&&e.seq>rel)&&!OHD().some(h=>h.offer_id===g.offer_id&&h.kind==='withdraw'); }
const SIGN_ID_TYPES=['nz_driver_licence','passport','nz_firearms_licence','kiwi_access_card','other_photo_id','known_to_tim'];
// the hash chain: each new offer event carries the fingerprint of the one before it in its chain (offer_event_chain())
function chainPush(arr,e){ const X=window.SIGN; if(!X) return; e.chain=e.offer_id||('p:'+e.property_id); const prev=arr.filter(x=>x.chain===e.chain&&x.hash).sort((a,b)=>b.seq-a.seq)[0];
  e.seq=prev?prev.seq+1:1; e.prev_hash=prev?prev.hash:X.ZERO; e.at=e.at||now(); e.detail=e.detail||{}; e.body=X.chainBody(e); e.hash=X.chainHash(e.prev_hash,e.body); }
function chainArr(a){ if(!a.__c){ Object.defineProperty(a,'push',{value:function(...xs){ xs.forEach(x=>chainPush(this,x)); return Array.prototype.push.apply(this,xs); },enumerable:false}); Object.defineProperty(a,'__c',{value:true,enumerable:false}); } return a; }
function sgMail(kind,to,extra){ const l=JSON.parse(localStorage.getItem('mockSignMail')||'[]'); if(localStorage.getItem('mockMailFail')===to) throw new Error('SMTP down');
  l.push(Object.assign({kind,to,at:now()},extra||{})); localStorage.setItem('mockSignMail',JSON.stringify(l)); (DB.email_log||=[]).push({id:DB.email_log.length+1,agreement_id:(extra&&extra.agreement_id)||null,at:now(),kind,recipients:to,subject:(extra&&extra.subject)||kind,ok:true,mock:true}); }
const sgEv=(g,actor,kind,detail)=>OE().push({id:OE().length+1,property_id:g.property_id,offer_id:g.offer_id,at:now(),actor,kind,detail:detail||{}});
// 024 freeze and withdrawal: offer_holds, offer_requests (Tim, 24 November 2026)
const OHD=()=>(DB.offer_holds||=[]), ORQ=()=>(DB.offer_requests||=[]), ODH=()=>(DB.offer_deposit_holders||=[]);
const holdActive=offerId=>OHD().some(h=>h.offer_id===offerId&&(h.kind==='withdraw'||!h.lifted_at));
const NEUTRAL_STOP='This version is no longer being signed. Tim will be in touch.', ASKED_STOP='Your request has gone to Tim. He will contact you straight away.';
const sgStopFor=(s,g)=>holdActive(g.offer_id)?NEUTRAL_STOP:s.void_at?'This version has been replaced. Tim will send you the new one.':ORQ().some(r=>r.signer_id===s.id&&!r.handled_at)?ASKED_STOP:sgCurrent(g);
function sgCurrent(g){ if(holdActive(g.offer_id)) return NEUTRAL_STOP; if(g.status==='replaced') return 'This version has been replaced. Tim will send you the new one.'; if(g.status==='locked') return 'Signing is finished, and the signed copy is locked.'; if(g.status==='cancelled') return 'This signing was stopped before anyone signed. Tim will send it to you again.';
  const ds=(DB.offer_drafts||[]).filter(x=>x.offer_id===g.offer_id), d=ds.find(x=>x.id===g.draft_id), o=PO().find(x=>x.id===g.offer_id);
  if(g.status==='withdrawn'||['withdrawn','lapsed','declined'].includes(o.status)) return 'This version is no longer being signed. Tim will be in touch.';   // 024: Tim tells them himself
  if(OAG().some(x=>x.offer_id===g.offer_id)) return 'This version is no longer being signed. Tim will be in touch.';
  if(g.document_id&&(ODC().find(x=>x.id===g.document_id)||{}).status!=='open') return 'This version is no longer being signed. Tim will be in touch.';
  if(d.number!==Math.max(...ds.map(x=>x.number))||!same(o.details,d.details)) return (g.round_no||1)>1?'This version is no longer being signed. Tim will be in touch.':'The offer has changed since it was sent for signing. Tim will send you the new version.'; return null; }
function sgReady(s,allowFinished){ const g=OSG().find(x=>x.id===s.signing_id); if(holdActive(g.offer_id)) throw new Error(NEUTRAL_STOP); if(s.void_at) throw new Error('This version has been replaced. Tim will send you the new one.'); const w=sgCurrent(g); if(w) throw new Error(w); if(ORQ().some(r=>r.signer_id===s.id&&!r.handled_at)) throw new Error(ASKED_STOP);
  if(g.status==='ready') throw new Error("Signing hasn't started yet"); if(g.status==='held') throw new Error('Tim is checking a change to the document. Signing carries on once he has.');
  if(g.status==='complete') throw new Error('Everyone has signed. The signed copy is being locked.'); if(s.finished_at&&!allowFinished) throw new Error('You have finished signing. Thank you.'); return g; }
const sgRequired=(g,pos)=>[...new Set(g.places.filter(p=>p.signer===pos).map(p=>p.id).concat(liveReviews().filter(r=>r.signing_id===g.id).flatMap(r=>r.places.filter(p=>p.signer===pos).map(p=>p.id))))];
function sgPlacesOk(pl,pages,n,needAll){ if(!Array.isArray(pl)||pl.length>6000) return false; const num=(v,lo,hi)=>typeof v==='number'&&v>=lo&&v<=hi;
  for(const x of pl){ if(!x||!/^[a-z]{3,8}:[A-Za-z0-9_.:-]{1,110}:s[0-9]{1,2}$/.test(x.id||'')||!num(x.signer,1,n)||!['initial','signature','name'].includes(x.kind)||!['filled','foot','term','block','ack','mark','change'].includes(x.why)) return false;
    if(!new RegExp(':s'+x.signer+'$').test(x.id)||!num(x.page,1,pages.length)) return false; const [w,h]=pages[x.page-1]; if(!(num(x.x,-1,w+1)&&num(x.y,-1,h+1)&&num(x.w,1,w+1)&&num(x.h,1,h+1))) return false; }
  if(new Set(pl.map(x=>x.id)).size!==pl.length) return false;
  if(needAll) for(let s=1;s<=n;s++){ if(!pl.some(p=>p.signer===s&&p.kind==='signature'&&p.why==='block')) return false; if(new Set(pl.filter(p=>p.signer===s&&p.why==='foot').map(p=>p.page)).size!==pages.length) return false; }
  return true; }
const PNG_RE=/^data:image\/png;base64,[A-Za-z0-9+/=]+$/;
function sgConsent(s,ua,net){ const g=sgReady(s); if(s.consent_at) return; s.consent_at=now(); s.user_agent=(ua||s.user_agent||'').slice(0,400); if(net) s.net_hash=net; sgEv(g,s.name,'sign_consent',{signing_id:g.id,signer:s.position}); }
function sgReceipt(s,guide,version,file,sha,pages){ const g=sgReady(s); if(!s.consent_at) throw new Error('Agree to sign electronically first'); if(!['cca','sale_purchase','chattels'].includes(guide)||(guide==='chattels'&&g.side!=='vendor')) throw new Error('Unknown guide');
  if(guide==='cca'&&(!g.cca_pages.length||JSON.stringify(pages||[])!==JSON.stringify(g.cca_pages))) throw new Error('Please read the Client and Customer Acknowledgement pages first');
  if(guide==='sale_purchase'&&(!/^[A-Za-z0-9._-]{1,120}\.pdf$/.test(file||'')||!version||String(version).length>60||(sha!=null&&!/^[0-9a-f]{64}$/.test(sha)))) throw new Error('Please open the guide first');
  if(OSC().some(r=>r.signer_id===s.id&&r.guide===guide)) return;
  const sp=guide==='sale_purchase'; OSC().push({id:OSC().length+1,signing_id:g.id,signer_id:s.id,guide,version:sp?version:null,file:sp?file:null,sha256:sp?(sha||null):null,pages:guide==='cca'?g.cca_pages.slice():[],at:now()}); sgEv(g,s.name,'sign_receipt',{signing_id:g.id,signer:s.position,guide,version:sp?version||null:null}); }
function sgMarks(s,sig,init){ const g=sgReady(s); if(!s.consent_at) throw new Error('Agree to sign electronically first'); if(!PNG_RE.test(sig||'')||sig.length>400000||sig.length<200) throw new Error('Please draw your signature');
  if(!PNG_RE.test(init||'')||init.length>200000||init.length<150) throw new Error('Please draw your initials'); if(liveTaps().some(t=>t.signer_id===s.id)) throw new Error('Your signature and initials are kept as you first used them');
  if(liveMarks().some(m=>m.signer_id===s.id&&['own_initials','own_signature'].includes(m.kind))) throw new Error('Your signature and initials are kept as you first used them');   // 029 review: never two drawings for one person
  // 026: every tap undone: the first drawing stays as it was, and this one is added
  if(OST().some(t=>t.signer_id===s.id)||OSD().some(r=>r.signer_id===s.id)){ OSD().push({id:OSD().length+1,signing_id:g.id,signer_id:s.id,sig_png:sig,init_png:init,by_name:s.name,at:now()}); sgEv(g,s.name,'sign_redrawn',{signing_id:g.id,signer:s.position,round:g.round_no||1,side:g.side||'purchaser'}); return; }
  s.sig_png=sig; s.init_png=init; s.marks_at=now(); }
function sgTap(s,place){ const g=sgReady(s); if(!s.consent_at) throw new Error('Agree to sign electronically first');
  if((g.round_no||1)===1&&(!OSC().some(r=>r.signer_id===s.id&&r.guide==='sale_purchase')||(g.cca_pages.length&&!OSC().some(r=>r.signer_id===s.id&&r.guide==='cca')))) throw new Error('Please read and tick the guides first');
  if(g.side==='vendor'&&!OSC().some(r=>r.signer_id===s.id&&r.guide==='chattels')) throw new Error('Please read the reminder about chattels first');
  const ink=sgInk(s); if(!ink.sig_png||!ink.init_png) throw new Error('Draw your signature and initials first'); const req=sgRequired(g,s.position); if(!req.includes(place)) throw new Error("That place isn't yours to sign");
  const t0=OST().find(t=>t.signer_id===s.id&&t.place_id===place);
  if(!t0) OST().push({id:OST().length+1,signing_id:g.id,signer_id:s.id,place_id:place,at:now()});
  else if(!tapLive(t0)){ if(OSU().filter(u=>u.signer_id===s.id&&u.action==='redo'&&Date.parse(u.at)>Date.now()-36e5).length>=30) throw new Error('You have tapped places again a lot in the last hour. Please call Tim on 027 562 7207'); OSU().push({id:OSU().length+1,signing_id:g.id,signer_id:s.id,tap_id:t0.id,mark_id:null,action:'redo',scope:'tap',by_name:s.name,at:now()}); }   // 026: tapped again
  return {done:liveTaps().filter(t=>t.signer_id===s.id&&req.includes(t.place_id)).length,of:req.length}; }
function sgFinish(s,ua,net,idType,witness){ const g=sgReady(s); if(!s.consent_at||!sgInk(s).sig_png) throw new Error('Agree, read the guides and draw your signature and initials first');
  const LT=liveTaps(), req=sgRequired(g,s.position), miss=req.filter(p=>!LT.some(t=>t.signer_id===s.id&&t.place_id===p)).length; if(miss) throw new Error(`There ${miss===1?'is':'are'} still ${miss===1?'1 place':miss+' places'} to do`);
  const taps=LT.filter(t=>t.signer_id===s.id).map(t=>t.place_id+'@'+t.at).join('\n');
  const seen=shaS(g.draft_sha256+':'+g.places_sha256+':'+liveReviews().filter(r=>r.signing_id===g.id).map(r=>r.places_sha256).join(',')+':'+s.position);
  Object.assign(s,{finished_at:now(),seen_sha256:seen,id_sighted:idType||s.id_sighted||null,witnessed_by:witness||s.witnessed_by||null,user_agent:(ua||s.user_agent||'').slice(0,400),net_hash:net||s.net_hash||null});
  sgEv(g,s.name,'sign_finished',{signing_id:g.id,signer:s.position,method:g.method,places:req.length,taps_sha256:shaS(taps),seen_sha256:seen,id_sighted:idType||s.id_sighted||null});
  const left=OSR().filter(x=>x.signing_id===g.id&&!x.void_at&&!x.finished_at).length; if(!left){ g.status='complete'; g.completed_at=now(); sgEv(g,'system','sign_complete',{signing_id:g.id,signers:OSR().filter(x=>x.signing_id===g.id).length}); }
  return {ok:true,complete:!left,signing_id:g.id}; }
// 026 offer_sign_do_undo: the signer's last step that stands, or their whole turn (their drawing cleared only if they ask); each undone step
// is an offer_sign_undos row, and the timeline says what was undone. A round held for Tim may still have its mark undone.
function sgUndo(s,scope,clear,by){ if(!['last','turn'].includes(scope)) throw new Error('Choose undo your last step, or start your turn again');
  if(scope==='last'&&clear) throw new Error('Your signature and initials are cleared only when you start your turn again');
  const g=OSG().find(x=>x.id===s.signing_id); if(holdActive(g.offer_id)) throw new Error(NEUTRAL_STOP); if(s.void_at) throw new Error('This version has been replaced. Tim will send you the new one.');
  const w=sgCurrent(g); if(w) throw new Error(w); if(ORQ().some(r=>r.signer_id===s.id&&!r.handled_at)) throw new Error(ASKED_STOP);
  if(g.status==='ready') throw new Error("Signing hasn't started yet"); if(g.status==='complete') throw new Error('Everyone has signed. The signed copy is being locked.');
  if(!['signing','held'].includes(g.status)) throw new Error("Signing isn't open, so there is nothing to undo");
  if(s.finished_at) throw new Error('You have finished signing, so your turn is closed. Tim can start the round again if something needs changing');
  if(OE().filter(e=>e.offer_id===g.offer_id&&e.kind==='sign_undone'&&(e.detail||{}).signing_id===g.id&&(e.detail||{}).signer===s.position&&Date.parse(e.at)>Date.now()-36e5).length>=30) throw new Error('You have undone a lot in the last hour. Please call Tim on 027 562 7207');
  const myT=liveTaps().filter(x=>x.signer_id===s.id), myM=liveMarks().filter(m=>m.signer_id===s.id); let taps=[], marks=[];
  if(scope==='last'){ const all=myT.map(x=>({k:'tap',x,at:x.at,ref:String(x.id).padStart(20,'0')})).concat(myM.map(m=>({k:'change',x:m,at:m.at,ref:m.id}))).sort((a,z)=>a.at<z.at?1:a.at>z.at?-1:(a.ref<z.ref?1:-1));
    if(!all.length) throw new Error('There is nothing of yours to undo on this round'); if(all[0].k==='tap') taps=[all[0].x]; else marks=[all[0].x]; }
  else { taps=myT; marks=myM; if(!taps.length&&!marks.length&&!(clear&&sgInk(s).sig_png)) throw new Error('There is nothing of yours to undo on this round'); }
  const ids=marks.map(m=>m.id); if(liveMarks().some(r=>r.kind==='reinstate'&&ids.includes(r.target)&&!ids.includes(r.id))) throw new Error("Someone has reinstated that since, so it can't be undone here. Ask Tim to start the round again");
  taps.forEach(x=>OSU().push({id:OSU().length+1,signing_id:g.id,signer_id:s.id,tap_id:x.id,mark_id:null,action:'undo',scope,by_name:by,at:now()}));
  marks.forEach(m=>OSU().push({id:OSU().length+1,signing_id:g.id,signer_id:s.id,tap_id:null,mark_id:m.id,action:'undo',scope,by_name:by,at:now()}));
  let cleared=false; if(scope==='turn'&&clear&&sgInk(s).sig_png){ OSD().push({id:OSD().length+1,signing_id:g.id,signer_id:s.id,sig_png:null,init_png:null,by_name:by,at:now()}); cleared=true; }
  if(g.status==='held'&&!liveMarks().some(m=>m.signing_id===g.id&&!liveReviews().some(r=>r.signing_id===g.id&&(r.marks||[]).includes(m.id)))) g.status='signing';
  sgEv(g,by,'sign_undone',{signing_id:g.id,round:g.round_no||1,side:g.side||'purchaser',signer:s.position,scope,taps:taps.length,places:taps.map(x=>x.place_id),changes:marks.length,change_ids:ids,change_kinds:marks.map(m=>m.kind),ink_cleared:cleared});
  if(marks.length) voidStaleReopened(g.id,by);
  const req=sgRequired(g,s.position); return {scope,taps:taps.length,changes:marks.length,ink_cleared:cleared,done:liveTaps().filter(x=>x.signer_id===s.id&&req.includes(x.place_id)).length,of:req.length}; }
// 026: "please initial the change" drafts that no longer ask for anything (offer_mail_void_stale_reopened): set aside, never removed
function voidStaleReopened(gid,by){ OMD().filter(m=>m.signing_id===gid&&m.kind==='reopened'&&m.status==='draft').forEach(m=>{ const s=OSR().find(x=>x.id===m.signer_id); if(!s) return;
  const owed=liveMarks().some(k=>k.signing_id===gid&&k.at<=m.created_at&&!liveTaps().some(l=>l.signer_id===s.id&&l.place_id===`chg:${k.id}:s${s.position}`)); if(owed) return;
  Object.assign(m,{status:'void',void_at:now(),void_by:by||'system',void_reason:'The change it asked them to initial was undone'}); OE().push({id:OE().length+1,property_id:m.property_id,offer_id:m.offer_id,at:now(),actor:by||'system',kind:'mail_set_aside',detail:{draft_id:m.id,kind:m.kind,reason:'change undone'}}); }); }
// 026: a held confirmation settles itself when the agreement is made (completed, or superseded) or the offer is withdrawn (discarded)
function holdSettle(oid,how,by,ag){ OCH().filter(x=>x.offer_id===oid&&!x.resolved_at).forEach(x=>Object.assign(x,{resolved_at:now(),resolved_by:by,resolved_as:how==='withdrawn'?'discarded':(x.round_id===ag.round_id&&x.accepted_at===ag.accepted_at&&x.date_text===ag.date_text?'completed':'superseded'),resolve_note:how==='withdrawn'?'The offer was withdrawn':null})); }
const sgTry=f=>{ try{ const r=f(); save(); return ok(r===undefined?null:r); }catch(e){ save(); return bad(e.message); } };
// ── emails as drafts (mirrors 024: offer_mail_drafts, offer_mail_log and their functions) ──
const OMD=()=>(DB.offer_mail_drafts||=[]), OML=()=>(DB.offer_mail_log||=[]);
const lowAll=a=>(a||[]).map(x=>String(x||'').trim().toLowerCase()).filter(Boolean);
// 030 after review: each side's own addresses (Tim's own never a party's; the offer's lawyer email isn't the purchasers' own)
const agentOwnE=()=>AGENTS.concat([OSET().agent_email]).map(x=>String(x||'').trim().toLowerCase()).filter(Boolean);
function vendorOwnE(offerId){ const o=PO().find(x=>x.id===offerId)||{}; return lowAll([...(DB.property_people||[]).filter(x=>x.property_id===o.property_id).map(x=>x.email),
  ...(DB.agreement_people||[]).filter(x=>(DB.agreements||[]).some(a=>a.id===x.agreement_id&&a.property_id===o.property_id)).map(x=>x.email),
  ...OSR().filter(x=>{ const g=OSG().find(y=>y.id===x.signing_id); return g&&g.offer_id===offerId&&g.side==='vendor'; }).map(x=>x.email)]).filter(e=>!agentOwnE().includes(e)); }
function purchaserOwnE(offerId){ const d=(PO().find(x=>x.id===offerId)||{}).details||{}, law=String((d.lawyer||{}).email||'').trim().toLowerCase();
  return lowAll([d.email,...(d.purchasers||[]).map(q=>q.email)]).filter(e=>e!==law&&!agentOwnE().includes(e)); }
function mailAllowed(offerId,kind,signerId){ const o=PO().find(x=>x.id===offerId); if(!o) return [];
  if(kind==='sign_link'||kind==='reopened'){ const sr=OSR().find(x=>x.id===signerId), g=sr&&OSG().find(x=>x.id===sr.signing_id); return sr&&g&&g.offer_id===offerId?lowAll([sr.email]):[]; }
  const d=o.details||{};
  // 030 (Agreed emails filled in): also the purchasers' lawyer's email and email for notices on the agreed draft's contact page
  if(kind==='agreed_purchasers'){ const ag=OAG().find(x=>x.offer_id===offerId), doc=ag&&ODC().find(x=>x.id===ag.document_id), dr=doc&&DB.offer_drafts.find(x=>x.id===doc.draft_id);
    return lowAll([d.email,...(d.purchasers||[]).map(q=>q.email),(d.lawyer||{}).email,...lowAll(((dr&&dr.placed)||[]).filter(x=>['pl_email','pl_service'].includes(x.id)).map(x=>x.text)).filter(e=>!vendorOwnE(offerId).includes(e))]).filter(x=>x.indexOf('@')>0); }
  if(kind==='agreed_vendors'){ const ag=OAG().find(x=>x.offer_id===offerId), doc=ag&&ODC().find(x=>x.id===ag.document_id), dr=doc&&DB.offer_drafts.find(x=>x.id===doc.draft_id), ags=(DB.agreements||[]).filter(x=>x.property_id===o.property_id).map(x=>x.id);
    const inForce=(DB.agreements||[]).filter(x=>x.property_id===o.property_id&&['signed','countersigned'].includes(x.status)).sort((x,y)=>String(y.created_at).localeCompare(String(x.created_at)))[0];   // 024: the vendor signers and the lawyer of the agreement in force
    const po=purchaserOwnE(offerId);   // 030 after review: the vendors' lawyer is never a purchaser's own address
    return lowAll([...OSR().filter(x=>{ const g=OSG().find(y=>y.id===x.signing_id); return g&&g.offer_id===offerId&&g.side==='vendor'&&!x.void_at; }).map(x=>x.email),...lowAll((DB.lawyer_links||[]).filter(x=>inForce&&x.agreement_id===inForce.id).map(x=>x.email)).filter(e=>!po.includes(e)),
      ...lowAll(((dr&&dr.placed)||[]).filter(x=>['vl_email','vl_service'].includes(x.id)).map(x=>x.text)).filter(e=>!po.includes(e))]).filter(x=>x.indexOf('@')>0); }
  if(kind==='withdraw_party'||kind==='withdraw_lawyer'){ let side=wdSide(offerId); if(!side) return []; if(kind==='withdraw_lawyer') side=side==='vendor'?'purchaser':'vendor'; const party=kind==='withdraw_party';
    if(side==='purchaser') return lowAll([party&&d.email,...(party?(d.purchasers||[]).map(q=>q.email):[]),(d.lawyer||{}).email]).filter(x=>x.indexOf('@')>0);
    const inForce=(DB.agreements||[]).filter(x=>x.property_id===o.property_id&&['signed','countersigned'].includes(x.status)).sort((x,y)=>String(y.created_at).localeCompare(String(x.created_at)))[0];
    const dr=(DB.offer_drafts||[]).filter(x=>x.offer_id===offerId).sort((x,y)=>y.number-x.number)[0];
    return lowAll([...(party?OSR().filter(x=>{ const g=OSG().find(y=>y.id===x.signing_id); return g&&g.offer_id===offerId&&g.side==='vendor'; }).map(x=>x.email):[]),...(party?(DB.property_people||[]).filter(x=>x.property_id===o.property_id&&x.role==='owner').map(x=>x.email):[]),...(DB.lawyer_links||[]).filter(x=>inForce&&x.agreement_id===inForce.id).map(x=>x.email),
      ...((dr&&dr.placed)||[]).filter(x=>['vl_email','vl_service'].includes(x.id)).map(x=>x.text)]).filter(x=>x.indexOf('@')>0); }
  return []; }
const wdSide=offerId=>((OHD().filter(h=>h.offer_id===offerId&&h.kind==='withdraw').sort((x,y)=>String(y.made_at).localeCompare(String(x.made_at)))[0])||{}).side||null;
// the other side's own phone or email (024 offer_mail_side_hit): forbid 'vendor' in anything to the purchasers, 'purchaser' in anything to the vendors
function mailSideHit(offerId,forbid,text){ const o=PO().find(x=>x.id===offerId); if(!o) return null; const d=o.details||{}, law=String((d.lawyer||{}).email||'').toLowerCase(), D=window.DRAFT;
  const own=forbid==='purchaser'?[{who:'a purchaser',email:d.email,phone:d.phone}].concat((d.purchasers||[]).map(q=>({who:'a purchaser',email:q.email,phone:q.phone})))
    :(DB.property_people||[]).filter(x=>x.property_id===o.property_id).map(x=>({who:'a vendor',email:x.email,phone:x.phone})).concat((DB.agreement_people||[]).filter(x=>(DB.agreements||[]).some(a=>a.id===x.agreement_id&&a.property_id===o.property_id)).map(x=>({who:'a vendor',email:x.email,phone:x.phone})))
      .concat(OSR().filter(x=>{ const g=OSG().find(y=>y.id===x.signing_id); return g&&g.offer_id===offerId&&g.side==='vendor'; }).map(x=>({who:'a vendor',email:x.email,phone:null})));
  // 025: the agent's own contact details are never a party's, even where the agent is the party (Tim selling his own property)
  const st_=OSET(), ownE=AGENTS.concat([st_.agent_email]).map(x=>String(x||'').trim().toLowerCase()), ownP=D?D.nsn(st_.agent_phone):'';
  const keep=own.map(x=>Object.assign({},x,{email:ownE.includes(String(x.email||'').trim().toLowerCase())?null:x.email,phone:D&&ownP&&D.nsn(x.phone)===ownP?null:x.phone}));
  return D?D.holdsOwn(text,D.ownContacts(keep.filter(x=>String(x.email||'').toLowerCase()!==law||!law))):null; }
const mailSide=(kind,signerId,offerId)=>kind==='agreed_purchasers'?'purchaser':kind==='agreed_vendors'?'vendor':kind==='withdraw_party'?wdSide(offerId):kind==='withdraw_lawyer'?({vendor:'purchaser',purchaser:'vendor'})[wdSide(offerId)]:((OSG().find(g=>g.id===(OSR().find(x=>x.id===signerId)||{}).signing_id))||{}).side||'purchaser';
function mailCheck(offerId,kind,signerId,to,cc,subject,body,sending){ const allowed=mailAllowed(offerId,kind,signerId);
  if(sending&&(String(subject||'')+' '+String(body||'')).indexOf('[Tim to')>=0) throw new Error('Fill or delete the marked blanks first.');
  if(!(to||[]).length||(to||[]).length+(cc||[]).length>12) throw new Error('Choose who it goes to');
  for(const x of (to||[]).concat(cc||[])) if(!allowed.includes(String(x).trim().toLowerCase())) throw new Error(`It can only go to the people on this side of the offer and their lawyer (${x} isn't one)`);
  if((kind==='sign_link'||kind==='reopened')&&(cc||[]).length) throw new Error('A signing email goes to its signer alone');
  if(!String(subject||'').trim()||String(subject).length>300) throw new Error('The subject needs 1 to 300 characters');
  if(!String(body||'').trim()||String(body).length>30000) throw new Error('The email needs some words (up to 30,000 characters)');
  if(kind==='sign_link'&&String(body).indexOf('[the signing link]')<0) throw new Error('Keep [the signing link] in the email: the personal link goes there when it is sent');
  const who=mailSideHit(offerId,mailSide(kind,signerId,offerId)==='vendor'?'purchaser':'vendor',subject+' '+body); if(who) throw new Error(`This email holds ${who}'s own phone or email. Each side sees only their own details and both lawyers'`); }
function mailInsert(actor,a){ const o=PO().find(x=>x.id===a.p_offer); if(!o) throw new Error('No such offer'); let g=null, ag=null;
  if(a.p_kind==='sign_link'||a.p_kind==='reopened'){ const sr=OSR().find(x=>x.id===a.p_signer); g=sr&&OSG().find(x=>x.id===sr.signing_id); if(!sr||!g||g.offer_id!==o.id) throw new Error('No such signer on this offer');
    if(g.method!=='link') throw new Error('This signer signs in person, on your device'); if(sr.void_at) throw new Error("This signer's version was replaced"); const w=sgCurrent(g); if(w) throw new Error(w);
    if(a.p_kind==='sign_link'&&(sr.finished_at||!['ready','signing'].includes(g.status))) throw new Error('Signing is held or finished, so no link is sent'); }
  else if(a.p_kind==='agreed_purchasers'||a.p_kind==='agreed_vendors'){ ag=OAG().find(x=>x.offer_id===o.id); if(!ag) throw new Error("The agreement hasn't been made yet");
    const at=a.p_attach||{}; if(at.path!==ag.path||at.sha256!==ag.sha256||!at.name||at.name.length<5) throw new Error('Attach the agreed copy'); }
  else if(a.p_kind==='withdraw_party'||a.p_kind==='withdraw_lawyer'){ if(!wdSide(o.id)) throw new Error('Record the withdrawal first'); if(a.p_signer||a.p_attach) throw new Error('A withdrawal email has no link or attachment'); }
  else throw new Error('Choose what kind of email it is');
  mailCheck(o.id,a.p_kind,a.p_signer||null,a.p_to,a.p_cc||[],a.p_subject,a.p_body);
  OMD().filter(m=>m.offer_id===o.id&&m.kind===a.p_kind&&m.status==='draft'&&(m.signer_id||null)===(a.p_signer||null)).forEach(m=>Object.assign(m,{status:'void',void_at:now(),void_by:actor,void_reason:'A newer draft replaced it'}));
  const m={id:uid(),offer_id:o.id,property_id:o.property_id,signing_id:g?g.id:null,signer_id:a.p_signer||null,agreement_id:ag?ag.id:null,kind:a.p_kind,to_addr:a.p_to,cc_addr:a.p_cc||[],subject:a.p_subject,body:a.p_body,attach:ag?a.p_attach:null,status:'draft',reviewed_at:null,reviewed_by:null,created_at:now(),created_by:actor,edited_at:null,sent_at:null,sent_by:null};
  OMD().push(m); OE().push({id:OE().length+1,property_id:o.property_id,offer_id:o.id,at:now(),actor,kind:'mail_drafted',detail:{draft_id:m.id,kind:m.kind,signing_id:m.signing_id,to:(m.to_addr||[]).length,cc:(m.cc_addr||[]).length}}); return m.id; }
// 029 (signing: places, chattels initials and four more marks): a signer's own initials, name or signature is checked by Tim in Round 1
// but initialled by nobody, and from Round 2 on it is not a change. Every new mark sits inside the page, clear of the date place and of
// other signers' places (guard_offer_mark_place); a side signing the whole agreement initials inside the chattels box (guard_offer_signing_chattels).
const OWN_K=['own_initials','own_name','own_signature'], isOwnK=k=>OWN_K.includes(k);
function chattelsRectOf(draftId){ const d=(DB.offer_drafts||[]).find(x=>x.id===draftId), m=d&&(DB.offer_blank_maps||[]).find(x=>x.id===d.map_id); return m?window.SIGN.chattelsArea(m.places||[]):null; }
function chattelsCheck(g){ const whole=(g.round_no||1)===1||!ORN().some(r=>r.document_id===g.document_id&&r.side===(g.side||'purchaser'))||!!OSET().resign_every_round; if(!whole) return;
  const cr=chattelsRectOf(g.draft_id); if(!cr) throw new Error('The places on the blank have no chattels area, so nobody can initial the chattels. Add the chattels area to the places on the blank, then load it again');
  [...new Set(g.places.filter(e=>e.kind==='signature'&&e.why==='block').map(e=>e.signer))].forEach(sn=>{ if(!g.places.some(e=>e.signer===sn&&e.kind==='initial'&&window.SIGN.insideOf(e,cr))) throw new Error(`Please check the signing places: everyone initials the chattels, inside the chattels box (signer ${sn} has no initials there)`); }); }
const ovl=(a,b)=>Math.max(0,Math.min(a.x+a.w,b.x+b.w)-Math.max(a.x,b.x))*Math.max(0,Math.min(a.y+a.h,b.y+b.h)-Math.max(a.y,b.y));
function hitsDate(draftId,page,rc){ const dp=datePlaceOf(draftId); if(!dp||dp.page!==page) return false; const d={x:dp.x,y:dp.y-2,w:dp.w||100,h:(dp.h||10)+2}; return ovl(d,rc)>0; }
function ownOk(kind,g,w,h){ const num=(v,lo,hi)=>typeof v==='number'&&v>=lo&&v<=hi; if(!g||typeof g!=='object'||!isOwnK(kind)) return false;
  if(!(num(g.x,0,w)&&num(g.y,0,h)&&num(g.w,8,400)&&num(g.h,4,160))||g.x+g.w>w||g.y+g.h>h) return false; if(kind==='own_initials'&&(g.w>200||g.h>100)) return false;
  if(kind==='own_name'&&(typeof g.text!=='string'||!num(g.size,6,14)||g.h>60)) return false; if(kind==='own_name'&&g.w<g.text.length*g.size*0.35) return false; return JSON.stringify(g).length<=2000; }
function insOk(g,w,h){ return !!g&&typeof g.text==='string'&&g.text.trim().length>=1&&g.text.length<=300&&g.text===g.text.trim()&&!/[\u0001-\u001F\u007F]/.test(g.text)&&g.x>=0&&g.x<=w&&g.y>=0&&g.y<=h&&g.size>=6&&g.size<=14; }
// guard_offer_mark_place, as the trigger runs it before every mark of these kinds goes in
function markPlaceGuard(g,s,m){ if(!['insert',...OWN_K].includes(m.kind)) return; const [w,h]=g.pages[m.page-1]||[0,0], geo=m.geometry||{};
  if(isOwnK(m.kind)){ if(!ownOk(m.kind,geo,w,h)) throw new Error("That doesn't sit on the page. Put it inside the page"); const ink=sgInk(s);
    if(m.kind==='own_initials'&&m.ink_png!==ink.init_png) throw new Error('Only your own initials, as you drew them, can be added');
    if(m.kind==='own_signature'&&m.ink_png!==ink.sig_png) throw new Error('Only your own signature, as you drew it, can be added');
    if(m.kind==='own_name'&&geo.text!==s.name) throw new Error('Only your own name, exactly as it is on the agreement, can be added'); }
  else if(!insOk(geo,w,h)) throw new Error("That doesn't sit on the page");
  const rc=isOwnK(m.kind)?{x:geo.x,y:geo.y,w:geo.w,h:geo.h}:chgRect(m.kind,geo);
  if(hitsDate(g.draft_id,m.page,rc)) throw new Error('That is where the date goes once the agreement is made. Put it somewhere else');
  const docSigns=g.document_id?ORN().filter(r=>r.document_id===g.document_id).map(r=>r.signing_id):[];
  const pls=sgAllPlaces(g).filter(e=>e.signer!==s.position).concat(isOwnK(m.kind)?docSigns.flatMap(id=>sgAllPlaces(OSG().find(x=>x.id===id))):[]);
  if(pls.some(e=>e.page===m.page&&ovl(e,rc)>0.5)) throw new Error("That would sit on someone else's place to sign or initial. Put it in a clear space"); }
// offer_sign_do_mark: added text (Round 1) or a signer's own initials, name or signature (any round), in person or by link
// by link in Round 1 the note, line, cross and reinstatement too, checked as on Tim's screen (Tim, 26 November 2026)
function sgDoMark(s,kind,page,geo,net,link,target){ const old_=['note','strike','cross','reinstate'].includes(kind); if(!['insert',...OWN_K].includes(kind)&&!(old_&&link)) throw new Error('Choose what to add');
  if(kind!=='reinstate'&&target) throw new Error('Only a reinstatement points at another mark'); let g=OSG().find(x=>x.id===s.signing_id);
  if((g.round_no||1)>1&&(kind==='insert'||old_)) throw new Error('In a counteroffer, that is a change: use the change tools');
  if((g.round_no||1)>1) g=sgReady(s,false);
  else { if(holdActive(g.offer_id)) throw new Error(NEUTRAL_STOP); if(s.void_at) throw new Error('This version has been replaced. Tim will send you the new one.'); const w=sgCurrent(g); if(w) throw new Error(w);
    if(ORQ().some(r=>r.signer_id===s.id&&!r.handled_at)) throw new Error(ASKED_STOP); if(!['signing','held'].includes(g.status)) throw new Error("Signing isn't open"); if(s.finished_at) throw new Error('You have finished signing. Thank you.'); }
  if((g.method==='link')!==!!link) throw new Error('Please try that again'); if(!s.consent_at) throw new Error('Agree to sign electronically first');
  const ink=sgInk(s); if(isOwnK(kind)&&(!ink.sig_png||!ink.init_png)) throw new Error('Draw your signature and initials first');
  if(OSM().filter(m=>m.signer_id===s.id&&Date.parse(m.at)>Date.now()-36e5).length>=30) throw new Error('You have marked the page a lot in the last hour. Please call Tim on 027 562 7207');
  if(link){ if(hits('sign_change',net,null,36e5)>=60) throw new Error('A lot of changes have been made from here in the last hour. Please call Tim on 027 562 7207'); OH().push({at:now(),kind:'sign_change',net}); }
  if(!(page>=1&&page<=g.pages.length)) throw new Error("That page isn't in the document"); const [w,h]=g.pages[page-1];
  if(old_){ if(!window.SIGN.markOk({kind,geometry:geo,target:kind==='reinstate'?target||'x':null},{w,h})) throw new Error("That mark doesn't sit on the page");
    if(kind==='reinstate'){ const t=liveMarks().find(x=>x.id===target&&x.signing_id===g.id); if(!t||!['strike','cross'].includes(t.kind)) throw new Error('Choose a line or crossed-out box to reinstate'); if(liveMarks().some(x=>x.target===t.id&&x.kind==='reinstate')) throw new Error('That has already been reinstated'); } }
  else if(kind==='insert'){ if(!insOk(geo,w,h)) throw new Error("That doesn't sit on the page"); const who=privateHit(PO().find(x=>x.id===g.offer_id),geo.text); if(who) throw new Error(`Those words hold ${who}'s own phone or email, so they can't go on the agreement. Only the lawyers' details go on it`); }
  else if(!ownOk(kind,geo,w,h)) throw new Error("That doesn't sit on the page. Put it inside the page");
  const m={id:uid(),signing_id:g.id,signer_id:s.id,by_name:s.name,kind,page,geometry:geo,target:kind==='reinstate'?target:null,at:now(),ink_png:kind==='own_initials'?ink.init_png:kind==='own_signature'?ink.sig_png:null};
  markPlaceGuard(g,s,m); OSM().push(m);
  if((g.round_no||1)===1){ g.status='held'; g.held_at=now(); sgEv(g,s.name,'sign_marked',{signing_id:g.id,mark_id:m.id,kind,page,signer:s.position,target:m.target,by_link:!!link,text:['insert','own_name','strike'].includes(kind)?geo.text:null}); }
  else sgEv(g,s.name,'sign_own_mark',{signing_id:g.id,round:g.round_no,side:g.side,mark_id:m.id,kind,page,signer:s.position,by_link:!!link,text:kind==='own_name'?geo.text:null});
  return {id:m.id,held:(g.round_no||1)===1,name:s.name,round:g.round_no||1,side:g.side||'purchaser',kind,page,address:(PT().find(x=>x.id===g.property_id)||{}).address}; }
// Tim's own changes to the places (offer_places_edits_ok), recorded on the round's timeline (sign_places_edited)
// (the database also keeps a later round's places off a signer's own marks from earlier rounds: ownClearCheck, as guard_offer_signing_own_clear)
const docOwnMarks=docId=>{ const sig=ORN().filter(r=>r.document_id===docId).map(r=>r.signing_id); return liveMarks().filter(m=>sig.includes(m.signing_id)&&isOwnK(m.kind)); };
function ownClearCheck(pl,docId){ if(!docId) return; const om=docOwnMarks(docId); if(pl.some(x=>om.some(m=>m.page===x.page&&ovl(x,{x:m.geometry.x,y:m.geometry.y,w:m.geometry.w,h:m.geometry.h})>0.5))) throw new Error("A signing place would cover a signer's own initials, name or signature from an earlier round. Move it to a clear space"); }
function placesEditsOk(pl,e,draftId,docId){ e=e||{}; if(typeof e!=='object'||JSON.stringify(e).length>60000) throw new Error('Please check the places you changed'); const A=e.added||[], M=e.moved||[], R=e.removed||[];
  ownClearCheck(pl,docId);
  A.concat(M).forEach(id=>{ const q=pl.find(x=>x.id===id); if(!q) throw new Error("Please check the places you changed: one of them isn't in the list"); if(hitsDate(draftId,q.page,q)) throw new Error('That is where the date goes once the agreement is made. Put the place somewhere else');
    if(pl.some(y=>y.signer!==q.signer&&y.page===q.page&&ovl(y,q)>0.5)) throw new Error("A place you added or moved sits on another signer's place. Put it in a clear space"); });
  A.forEach(id=>{ if(!/^ack:tim[A-Za-z0-9-]{1,60}:s[0-9]{1,2}$/.test(id)) throw new Error('Please check the places you added'); });
  R.forEach(x=>{ if(!x||typeof x!=='object'||String(x.id||'').length<3||String(x.id).length>140||String(x.label||'').length>400||pl.some(q=>q.id===x.id)) throw new Error('Please check the places you removed'); });
  const byWhy={}; pl.forEach(x=>{ byWhy[x.why]=(byWhy[x.why]||0)+1; });
  return {added:A,moved:M,removed:R,checked:{sent_sha256:shaS(JSON.stringify(pl)),sent:pl.length,sent_by_why:byWhy,added_or_moved_clear:A.length+M.length,removed_absent:R.length,own_marks_kept_clear:docId?docOwnMarks(docId).length:0,
    proposed_sha256_screen:/^[0-9a-f]{64}$/.test(String(e.proposed_sha256||''))?e.proposed_sha256:null,proposed_screen:typeof e.proposed==='number'?e.proposed:null}}; }
function placesEditedEv(r,ed,me){ if(r.existing||!(ed.added.length+ed.moved.length+ed.removed.length)) return; const g=OSG().find(x=>x.id===r.id);
  sgEv(g,me.email,'sign_places_edited',{signing_id:g.id,round:g.round_no||1,side:g.side||'purchaser',added:ed.added.length,moved:ed.moved.length,removed:ed.removed.length,added_ids:ed.added,moved_ids:ed.moved,removed_places:ed.removed,places_sha256:g.places_sha256,checked:ed.checked}); }
function signRpc(name,a,me){ if(!me||!AGENTS.includes(me.email)) return bad('Only Tim can do this');
  const person=id=>{ const s=OSR().find(x=>x.id===id); if(!s) throw new Error('No such signer'); const g_=OSG().find(g=>g.id===s.signing_id); if(g_.method!=='in_person') throw new Error('This purchaser signs by their own link'); if(s.void_at||['cancelled','replaced','withdrawn'].includes(g_.status)) throw new Error('This signing has stopped, so this turn is closed'); return s; };
  if(name==='agent_mail_draft_add') return sgTry(()=>mailInsert(me.email,a));
  if(name==='agent_mail_draft_unstick') return sgTry(()=>{ const m=OMD().find(x=>x.id===a.p_draft); if(!m) throw new Error('No such email'); if(m.status!=='sending') throw new Error("This email isn't waiting on a send");
    OML().filter(l=>l.draft_id===m.id&&l.status==='pending').forEach(l=>Object.assign(l,{status:'unconfirmed',error:'Tim checked it had not arrived',done_at:now()})); Object.assign(m,{status:'draft',reviewed_at:null}); return null; });
  if(name==='agent_mail_draft_edit') return sgTry(()=>{ const m=OMD().find(x=>x.id===a.p_draft); if(!m) throw new Error('No such email'); if(m.status!=='draft') throw new Error('This email was sent or set aside, so it is kept as it was');
    mailCheck(m.offer_id,m.kind,m.signer_id,a.p_to,a.p_cc||[],a.p_subject,a.p_body); Object.assign(m,{to_addr:a.p_to,cc_addr:a.p_cc||[],subject:a.p_subject,body:a.p_body,edited_at:now(),edited_by:me.email,reviewed_at:null,reviewed_by:null});
    OE().push({id:OE().length+1,property_id:m.property_id,offer_id:m.offer_id,at:now(),actor:me.email,kind:'mail_edited',detail:{draft_id:m.id,kind:m.kind}}); return null; });
  if(name==='agent_mail_draft_review') return sgTry(()=>{ const m=OMD().find(x=>x.id===a.p_draft); if(!m) throw new Error('No such email'); if(m.status!=='draft') throw new Error('This email was sent or set aside, so it is kept as it was'); Object.assign(m,{reviewed_at:a.p_reviewed?now():null,reviewed_by:a.p_reviewed?me.email:null}); return null; });
  if(name==='agent_mail_draft_void') return sgTry(()=>{ const m=OMD().find(x=>x.id===a.p_draft); if(!m) throw new Error('No such email'); if(m.status!=='draft') throw new Error('This email was sent or set aside, so it is kept as it was'); Object.assign(m,{status:'void',void_at:now(),void_by:me.email,void_reason:a.p_reason||null});
    OE().push({id:OE().length+1,property_id:m.property_id,offer_id:m.offer_id,at:now(),actor:me.email,kind:'mail_set_aside',detail:{draft_id:m.id,kind:m.kind}}); return null; });
  if(name==='agent_signing_turn_ok'){ const s=OSR().find(x=>x.id===a.p_signer), g=s&&OSG().find(x=>x.id===s.signing_id); return ok(!!(s&&g&&g.id===a.p_signing&&g.offer_id===a.p_offer&&g.property_id===a.p_property&&g.method==='in_person'&&!s.void_at)); }
  if(name==='agent_offer_chain_check') return ok(window.SIGN.verifyChain(OE().filter(e=>e.offer_id===a.p_offer)));
  if(name==='agent_signing_release') return sgTry(()=>{ if(!['in_person','link'].includes(a.p_method)) throw new Error('Choose in person or by link');
    const d=(DB.offer_drafts||[]).find(x=>x.id===a.p_draft); if(!d) throw new Error('No such draft'); const o=PO().find(x=>x.id===d.offer_id);
    if(holdActive(o.id)) throw new Error('This offer is frozen or withdrawn, so nothing is released for signing. Unfreeze it first; a withdrawn offer is never signed again');
    if(!(DB.offer_draft_approvals||[]).some(x=>x.draft_id===d.id&&x.sha256===d.sha256)) throw new Error('Approve the draft first');
    if(d.number!==Math.max(...DB.offer_drafts.filter(x=>x.offer_id===d.offer_id).map(x=>x.number))) throw new Error('There is a newer draft of this offer. Use that one');
    if(!same(o.details,d.details)) throw new Error('The offer has changed since this draft. Re-draft and approve it first');
    { const ft=(d.placed||[]).find(x=>x.id==='further_terms'); if(!(d.edits&&'term_last' in d.edits)||(ft&&(ft.terms||[]).length&&!(ft.term_boxes||[]).length)) throw new Error('This draft was made before signing was added. Make a fresh draft from the offer, then choose Ready to sign.'); }   // 024: drafts from before the numbering
    if(['withdrawn','lapsed','declined'].includes(o.status)) throw new Error('This offer has been withdrawn, declined or has lapsed');
    if(ODC().some(x=>x.offer_id===o.id&&['open','agreed'].includes(x.status))) throw new Error('This offer already has a signed Round 1. For a fresh copy, close the current document first');
    if(ODC().some(x=>x.draft_id===d.id)) throw new Error('That draft belongs to a closed document. Re-draft the offer for a fresh copy');
    const ex=OSG().find(g=>g.draft_id===d.id&&(g.round_no||1)===1&&!['cancelled','withdrawn'].includes(g.status)); if(ex) return {id:ex.id,existing:true};
    const ppl=d.details.purchasers||[], n=ppl.length; if(n<1||n>12) throw new Error('The offer needs 1 to 12 purchasers');
    const pages=a.p_pages; if(!Array.isArray(pages)||!pages.length||pages.length>400||pages.some(s=>!Array.isArray(s)||s.length!==2||!(s[0]>=50&&s[0]<=5000)||!(s[1]>=50&&s[1]<=5000))) throw new Error('Please check the page sizes');
    if(!sgPlacesOk(a.p_places,pages,n,true)) throw new Error('Please check the signing places: every purchaser needs a signature and initials at the foot of every page');
    const cca=[...new Set((a.p_cca_pages||[]))].sort((x,y)=>x-y); if(cca.some(x=>x<1||x>pages.length)) throw new Error('Please check the acknowledgement pages');
    if(a.p_method==='link') ppl.forEach((p,i)=>{ const em=String(p.email||'').trim().toLowerCase(); if(!em||!/^[^@\s<>"]+@[^@\s<>"]+\.[^@\s<>"]+$/.test(em)) throw new Error(`Purchaser ${i+1} has no email to send a link to. Add it with Correct details, or sign in person`);
      if(ppl.filter(q=>String(q.email||'').trim().toLowerCase()===em).length>1) throw new Error('Two purchasers have the same email. Each needs their own to sign by link'); });
    const g={id:uid(),offer_id:o.id,property_id:o.property_id,draft_id:d.id,draft_sha256:d.sha256,method:a.p_method,pages,places:JSON.parse(JSON.stringify(a.p_places)),places_sha256:shaS(JSON.stringify(a.p_places)),cca_pages:cca,status:'ready',round_no:1,side:'purchaser',document_id:null,base_round_id:null,released_by:me.email,released_at:now(),sent_at:null,held_at:null,completed_at:null,locked_at:null,replaced_at:null,replaced_by:null};
    chattelsCheck(g); OSG().push(g); ppl.forEach((p,i)=>OSR().push({id:uid(),signing_id:g.id,position:i+1,name:([p.first,p.last].map(x=>String(x||'').trim()).filter(Boolean).join(' ')||'Purchaser '+(i+1)).slice(0,250),email:String(p.email||'').trim().toLowerCase()||null,
      token_hash:null,link_sent_at:null,link_expires_at:null,code_hash:null,code_expires_at:null,code_tries:0,codes_sent:0,codes_window_at:null,session_hash:null,session_expires_at:null,opened_at:null,verified_at:null,consent_at:null,sig_png:null,init_png:null,marks_at:null,id_sighted:null,witnessed_by:null,finished_at:null,seen_sha256:null,user_agent:null,net_hash:null,void_at:null}));
    OSG().filter(x=>x.offer_id===o.id&&x.id!==g.id&&['ready','signing','held','complete'].includes(x.status)).forEach(x=>{ const c=OSR().filter(s=>s.signing_id===x.id&&s.finished_at).length;
      OSR().filter(s=>s.signing_id===x.id).forEach(s=>Object.assign(s,{void_at:now(),token_hash:null,session_hash:null,code_hash:null})); Object.assign(x,{status:'replaced',replaced_at:now(),replaced_by:g.id}); sgEv(x,me.email,'sign_replaced',{signing_id:x.id,replaced_by:g.id,finished:c}); });
    sgEv(g,me.email,'sign_released',{signing_id:g.id,draft_id:d.id,number:d.number,sha256:d.sha256,method:g.method,signers:n,places:g.places.length,places_sha256:g.places_sha256,cca_pages:cca});
    return {id:g.id,existing:false}; });
  if(name==='agent_signing_cancel') return sgTry(()=>{ const g=OSG().find(x=>x.id===a.p_signing); if(!g) throw new Error('No such signing'); if(!['ready','signing'].includes(g.status)) throw new Error(`This signing can't be changed now (${g.status})`);
    const who=OSR().filter(s=>s.signing_id===g.id&&(s.consent_at||OST().some(t=>t.signer_id===s.id))).map(s=>s.name); if(who.length) throw new Error(`${who.join(', ')} ${who.length>1?'have':'has'} started signing, so how they sign can't be changed. To start again, correct the offer and re-draft it`);
    OSR().filter(s=>s.signing_id===g.id).forEach(s=>Object.assign(s,{void_at:now(),token_hash:null,session_hash:null,code_hash:null})); g.status='cancelled';
    sgEv(g,me.email,'sign_cancelled',{signing_id:g.id,method:g.method,links_sent:!!g.sent_at,reason:String(a.p_reason||'').trim().slice(0,300)||null}); return {ok:true,draft_id:g.draft_id}; });
  if(name==='agent_signing_start') return sgTry(()=>{ const g=OSG().find(x=>x.id===a.p_signing); if(!g) throw new Error('No such signing'); if(g.method!=='in_person') throw new Error('This signing is by link: use Send');
    const w=sgCurrent(g); if(w) throw new Error(w); if(g.status!=='ready') return; g.status='signing'; g.sent_at=now(); sgEv(g,me.email,'sign_started',{signing_id:g.id,method:'in_person'}); });
  if(name==='agent_signing_consent') return sgTry(()=>sgConsent(person(a.p_signer),a.p_ua,null));
  if(name==='agent_signing_receipt') return sgTry(()=>sgReceipt(person(a.p_signer),a.p_guide,a.p_version,a.p_file,a.p_sha256,a.p_pages));
  if(name==='agent_signing_marks') return sgTry(()=>sgMarks(person(a.p_signer),a.p_sig,a.p_init));
  if(name==='agent_signing_tap') return sgTry(()=>sgTap(person(a.p_signer),a.p_place));
  // 029 (Tim, 26 November 2026): in person, each turn finishes only once Tim logs the photo ID he checked and ticks that he watched them sign
  if(name==='agent_signing_finish') return bad('Choose the photo ID you checked, and tick that you checked it and watched them sign');
  // or, after a warning, Tim's explicit choice to finish without one ('no_id_warned'); an empty choice is refused (029, 17:57)
  if(name==='agent_signing_finish_checked') return sgTry(()=>{ const s=person(a.p_signer), none=a.p_id_type==='no_id_warned'; if(!none&&!PHOTO_IDS.includes(a.p_id_type)) throw new Error('Choose the photo ID you checked for '+s.name);
    if(a.p_checked!==true) throw new Error(none?`Confirm that you are finishing for ${s.name} without an ID check`:`Tick that you checked ${s.name}'s ID and watched them sign`); const g=OSG().find(x=>x.id===s.signing_id); const r=sgFinish(s,a.p_ua,null,none?null:a.p_id_type,'Tim McGuire');
    if(none){ sgEv(g,me.email,'sign_no_id_check',{signing_id:g.id,round:g.round_no||1,side:g.side||'purchaser',signer:s.position,signer_id:s.id,by:'Tim McGuire',warned:true,note:'Signed in person without an identity check'}); return r; }
    sgEv(g,me.email,'sign_id_checked',{signing_id:g.id,round:g.round_no||1,side:g.side||'purchaser',signer:s.position,signer_id:s.id,id_type:a.p_id_type,checked_by:'Tim McGuire',watched:true}); return r; });
  if(name==='agent_signing_mark') return sgTry(()=>{ const s=person(a.p_signer), g=OSG().find(x=>x.id===s.signing_id);
    if(['insert',...OWN_K].includes(a.p_kind)){ if(a.p_target) throw new Error('Only a reinstatement points at another mark'); return sgDoMark(s,a.p_kind,a.p_page,a.p_geometry,null,false); } if((g.round_no||1)>1) throw new Error('In a counteroffer, use the change tools'); if(s.void_at) throw new Error('This version has been replaced'); const w=sgCurrent(g); if(w) throw new Error(w);
    if(!['signing','held'].includes(g.status)) throw new Error("Signing isn't open"); if(!s.consent_at) throw new Error('Agree to sign electronically first');
    if(!(a.p_page>=1&&a.p_page<=g.pages.length)) throw new Error("That page isn't in the document"); const [w_,h_]=g.pages[a.p_page-1];
    const m={id:uid(),signing_id:g.id,signer_id:s.id,by_name:s.name,kind:a.p_kind,page:a.p_page,geometry:a.p_geometry,target:a.p_kind==='reinstate'?a.p_target:null,at:now()};
    if(!window.SIGN.markOk(m,{w:w_,h:h_})) throw new Error("That mark doesn't sit on the page");
    if(a.p_kind==='reinstate'){ const t=liveMarks().find(x=>x.id===a.p_target&&x.signing_id===g.id); if(!t||!['strike','cross'].includes(t.kind)) throw new Error('Choose a line or crossed-out box to reinstate'); if(liveMarks().some(x=>x.target===t.id&&x.kind==='reinstate')) throw new Error('That has already been reinstated'); }
    else if(a.p_target) throw new Error('Only a reinstatement points at another mark');
    OSM().push(m); g.status='held'; g.held_at=now(); sgEv(g,s.name,'sign_marked',{signing_id:g.id,mark_id:m.id,kind:m.kind,page:m.page,signer:s.position,target:a.p_target||null}); return {id:m.id}; });
  if(name==='agent_signing_review') return sgTry(()=>{ const g=OSG().find(x=>x.id===a.p_signing); if(!g) throw new Error('No such signing'); if(g.status!=='held') throw new Error('Nothing is waiting for you to check'); const w=sgCurrent(g); if(w) throw new Error(w);
    const ms=liveMarks().filter(m=>m.signing_id===g.id&&!liveReviews().some(r=>r.signing_id===g.id&&r.marks.includes(m.id))).map(m=>m.id), n=OSR().filter(s=>s.signing_id===g.id).length, pl=a.p_places||[];
    if(!sgPlacesOk(pl,g.pages,n,false)) throw new Error('Please check the places for the initials');
    const need=ms.filter(id=>!isOwnK((OSM().find(m=>m.id===id)||{}).kind));   // 029: a signer's own mark needs nobody's initials
    if(pl.length!==need.length*n||pl.some(x=>x.why!=='mark'||x.kind!=='initial'||!need.includes(x.ref)||x.id!==`mark:${x.ref}:s${x.signer}`)) throw new Error('Each purchaser initials each mark once');
    OSV().push({id:OSV().length+1,signing_id:g.id,marks:ms,places:JSON.parse(JSON.stringify(pl)),places_sha256:shaS(JSON.stringify(pl)),reviewed_by:me.email,at:now()});
    let re=0; OSR().filter(s=>s.signing_id===g.id&&s.finished_at&&!s.void_at).forEach(s=>{ s.finished_at=null; s.seen_sha256=null; re++; }); g.status='signing';
    sgEv(g,me.email,'sign_reviewed',{signing_id:g.id,marks:ms,places:pl.length,reopened:re}); return {ok:true,marks:ms.length,reopened:re}; });
  if(name==='agent_round_present') return sgTry(()=>roundPresent(a,me));
  if(name==='agent_signing_release_edited'){ let ed; try{ ed=placesEditsOk(a.p_places||[],a.p_edits,a.p_draft,null); }catch(e){ return bad(e.message); }
    return signRpc('agent_signing_release',a,me).then(r=>{ if(r.error) return r; placesEditedEv(r.data,ed,me); save(); return {data:Object.assign({},r.data,{edited:ed}),error:null}; }); }
  if(name==='agent_round_present_edited') return sgTry(()=>{ const doc=ODC().find(x=>x.offer_id===a.p_offer&&x.status==='open'); if(!doc) return roundPresent(a,me);
    const ed=placesEditsOk(a.p_places||[],a.p_edits,doc.draft_id,doc.id), r=roundPresent(a,me); placesEditedEv(r,ed,me); return Object.assign({},r,{edited:ed}); });
  if(name==='agent_round_change') return sgTry(()=>sgChange(person(a.p_signer),a));
  if(name==='agent_offer_layers') return sgTry(()=>{ const doc=ODC().filter(x=>x.offer_id===a.p_offer&&(a.p_document?x.id===a.p_document:['open','agreed'].includes(x.status))).sort((x,y)=>y.number-x.number)[0]; return doc?{document:doc,layers:docLayers(doc.id,1e5)}:{document:null,layers:[]}; });
  if(name==='agent_document_close') return sgTry(()=>{ const o=PO().find(x=>x.id===a.p_offer); if(!o) throw new Error('No such offer'); const doc=ODC().find(x=>x.offer_id===o.id&&x.status==='open'); if(!doc) throw new Error('There is no open document to close');
    const why=String(a.p_reason||'').trim(); if(why.length<3||why.length>500) throw new Error('Say why you are starting a fresh copy (3 to 500 characters)');
    const stopped=stopSignings(o.id,doc.id,me.email,'The document was closed for a fresh copy','cancelled'), rounds=ORN().filter(r=>r.document_id===doc.id).length; docClose(o.id,me.email,why);
    sgEv({property_id:o.property_id,offer_id:o.id},me.email,'document_closed',{document_id:doc.id,document:doc.number,rounds,stopped,reason:why}); return {ok:true,document:doc.number,rounds,stopped}; });
  if(name==='agent_negotiation_withdraw') return sgTry(()=>negWithdraw(a,me));
  function negWithdraw(a,me){ if(!['purchaser','vendor'].includes(a.p_side)) throw new Error('Choose who withdrew: the purchasers or the vendors'); const o=PO().find(x=>x.id===a.p_offer&&x.source!=='manual'); if(!o) throw new Error('No such offer');
    if(OAG().some(x=>x.offer_id===o.id)) throw new Error("The agreement has been made, so it can't be withdrawn here. Talk to the lawyers"); if(['withdrawn','lapsed','declined'].includes(o.status)) throw new Error('This offer has already been withdrawn, declined or has lapsed');
    const at=a.p_at||now(); if(Date.parse(at)>Date.now()+3e5||Date.parse(at)<Date.parse(o.received_at)-6e4) throw new Error('The time needs to be between when the offer came in and now'); if(String(a.p_note||'').length>500) throw new Error('The note is too long');
    const why=a.p_side==='vendor'?'The vendors declined':'The purchasers withdrew', st=a.p_side==='vendor'?'declined':'withdrawn', stopped=stopSignings(o.id,null,me.email,why,'withdrawn'), closed=docClose(o.id,me.email,why); const from=o.status; Object.assign(o,{status:st,status_at:at,status_by:me.email});
    sgEv({property_id:o.property_id,offer_id:o.id},me.email,'withdrawn',{side:a.p_side,status:st,from,at,note:String(a.p_note||'').trim()||null,stopped,document_closed:closed}); return {ok:true,stopped,status:st}; }
  // freeze, unfreeze, withdraw now, let a requester carry on, and who holds the deposit (mirror 024)
  const reason=(t,msg)=>{ t=String(t||'').trim(); if(t.length<3||t.length>500) throw new Error(msg); return t; };
  if(name==='agent_offer_freeze') return sgTry(()=>{ const o=PO().find(x=>x.id===a.p_offer); if(!o) throw new Error('No such offer'); if(OAG().some(x=>x.offer_id===o.id)) throw new Error('The agreement has been made. Talk to the lawyers');
    if(holdActive(o.id)) throw new Error('This offer is already frozen or withdrawn'); const why=reason(a.p_reason,'Say why (3 to 500 characters)'); let rq=null;
    if(a.p_request){ rq=ORQ().find(x=>x.id===a.p_request&&x.offer_id===o.id); if(!rq) throw new Error('No such request'); }
    const asked=String(a.p_asked_by||'').trim()||(rq?rq.side+' request':'Tim McGuire');
    const h={id:uid(),offer_id:o.id,property_id:o.property_id,kind:'freeze',side:null,person:asked.slice(0,250),reason:why,told_at:rq?rq.at:null,told_how:rq?'link_request':null,request_id:rq?rq.id:null,made_by:me.email,made_at:now(),lifted_at:null,lifted_by:null,lift_note:null}; OHD().push(h);
    ORQ().filter(x=>x.offer_id===o.id&&!x.handled_at).forEach(x=>Object.assign(x,{handled_at:now(),handled_by:me.email,handled_as:'freeze'}));
    sgEv({property_id:o.property_id,offer_id:o.id},me.email,'offer_frozen',{hold_id:h.id,reason:why,asked_by:String(a.p_asked_by||'').trim()||(rq?rq.side:'Tim'),request_id:rq?rq.id:null}); return h.id; });
  if(name==='agent_offer_unfreeze') return sgTry(()=>{ if(OHD().some(h=>h.offer_id===a.p_offer&&h.kind==='withdraw')) throw new Error('This offer was withdrawn, so it stays stopped');
    const h=OHD().find(x=>x.offer_id===a.p_offer&&x.kind==='freeze'&&!x.lifted_at); if(!h) throw new Error("This offer isn't frozen"); const why=reason(a.p_note,'Say why it carries on (3 to 500 characters)');
    Object.assign(h,{lifted_at:now(),lifted_by:me.email,lift_note:why}); sgEv(h,me.email,'offer_unfrozen',{hold_id:h.id,note:why}); return null; });
  if(name==='agent_offer_withdraw_now') return sgTry(()=>{ if(!['purchaser','vendor'].includes(a.p_side)) throw new Error('Choose who directed it: the purchasers or the vendors');
    const person=String(a.p_person||'').trim(); if(person.length<2||person.length>250) throw new Error('Choose which person directed it'); const why=reason(a.p_reason,'Give the reason (3 to 500 characters)');
    if(!['in_person','phone','email','link_request'].includes(a.p_told_how)) throw new Error('Choose how you were told'); if(!a.p_told_at) throw new Error('Say when you were told');
    const o=PO().find(x=>x.id===a.p_offer); if(!o) throw new Error('No such offer'); if(OHD().some(h=>h.offer_id===o.id&&h.kind==='withdraw')) throw new Error('This offer has already been withdrawn');
    if(a.p_request&&!ORQ().some(x=>x.id===a.p_request&&x.offer_id===o.id)) throw new Error('No such request on this offer');
    const r={data:negWithdraw({p_offer:o.id,p_side:a.p_side,p_at:a.p_told_at,p_note:('Directed by '+person+': '+why).slice(0,500)},me)};
    OHD().filter(h=>h.offer_id===o.id&&h.kind==='freeze'&&!h.lifted_at).forEach(h=>Object.assign(h,{lifted_at:now(),lifted_by:me.email,lift_note:'Withdrawn'}));
    const h={id:uid(),offer_id:o.id,property_id:o.property_id,kind:'withdraw',side:a.p_side,person,reason:why,told_at:a.p_told_at,told_how:a.p_told_how,request_id:a.p_request||null,made_by:me.email,made_at:now(),lifted_at:null,lifted_by:null,lift_note:null}; OHD().push(h); holdSettle(o.id,'withdrawn',me.email,null);   // 026
    ORQ().filter(x=>x.offer_id===o.id&&!x.handled_at).forEach(x=>Object.assign(x,{handled_at:now(),handled_by:me.email,handled_as:'withdraw'}));
    sgEv(h,me.email,'offer_withdrawn_now',{hold_id:h.id,side:a.p_side,person,reason:why,told_at:a.p_told_at,told_how:a.p_told_how,request_id:a.p_request||null,stopped:(r.data||{}).stopped}); return h.id; });
  if(name==='agent_offer_request_carry_on') return sgTry(()=>{ const rq=ORQ().find(x=>x.id===a.p_request); if(!rq||rq.handled_at) throw new Error('No open request'); const why=reason(a.p_note,'Say what you agreed with them (3 to 500 characters)');
    Object.assign(rq,{handled_at:now(),handled_by:me.email,handled_as:'carry_on'}); sgEv(rq,me.email,'request_carry_on',{request_id:rq.id,note:why}); return null; });
  if(name==='agent_offer_deposit_holder') return sgTry(()=>{ const o=PO().find(x=>x.id===a.p_offer); if(!o) throw new Error('No such offer'); const ag=OAG().find(x=>x.offer_id===o.id); if(!ag) throw new Error("The agreement hasn't been made yet");
    if(!['nzret','vendor_lawyer','other'].includes(a.p_holder)) throw new Error('Choose who holds the deposit'); const other=String(a.p_other||'').trim(); if(a.p_holder==='other'&&(other.length<3||other.length>200)) throw new Error('Type who holds the deposit (3 to 200 characters)');
    const ks=(ag.terms||{}).kiwisaver===true||(o.details||{}).kiwisaver===true, rec=ks?'vendor_lawyer':'nzret', warned=ks&&a.p_holder!=='vendor_lawyer', byDef=a.p_default===true;
    if(byDef&&(a.p_holder!==rec||ODH().some(x=>x.offer_id===o.id))) throw new Error('The recommended holder is used only when nothing has been chosen');
    const row={id:ODH().length+1,offer_id:o.id,property_id:o.property_id,agreement_id:ag.id,holder:a.p_holder,other_text:a.p_holder==='other'?other:null,recommended:rec,kiwisaver:ks,warned,by_default:byDef,chosen_by:me.email,chosen_at:now()}; ODH().push(row);
    sgEv({property_id:o.property_id,offer_id:o.id},me.email,'deposit_holder_chosen',{id:row.id,holder:a.p_holder,other:row.other_text,recommended:rec,kiwisaver:ks,by_default:byDef,agreement_id:ag.id}); return {id:row.id,holder:a.p_holder,recommended:rec,warned,by_default:byDef}; });
  // 026: undo on Tim's device, Tim starting a round again, going back to the last sealed round, and Confirm held while frozen
  if(name==='agent_signing_undo') return sgTry(()=>{ const s=person(a.p_signer); return sgUndo(s,a.p_scope,a.p_clear===true,s.name); });
  if(name==='agent_signing_revert_round') return sgTry(()=>{ const why=reason(a.p_reason,'Say why you are starting this round again (3 to 500 characters)'); const g=OSG().find(x=>x.id===a.p_signing); if(!g) throw new Error('No such signing');
    if(!['ready','signing','held','complete'].includes(g.status)||ORN().some(r=>r.signing_id===g.id)) throw new Error('This round is sealed or stopped, so it is kept exactly as it is');
    if(OAG().some(x=>x.offer_id===g.offer_id)) throw new Error('The agreement has been made. Talk to the lawyers'); if(OHD().some(h=>h.offer_id===g.offer_id&&h.kind==='withdraw')) throw new Error('This offer was withdrawn, so it stays stopped');
    const T_=liveTaps().filter(x=>x.signing_id===g.id), M_=liveMarks().filter(m=>m.signing_id===g.id), F_=OSR().filter(x=>x.signing_id===g.id&&x.finished_at&&!x.void_at);
    if(!T_.length&&!M_.length&&!F_.length) throw new Error('Nothing has been done on this round yet, so there is nothing to start again');
    T_.forEach(x=>OSU().push({id:OSU().length+1,signing_id:g.id,signer_id:x.signer_id,tap_id:x.id,mark_id:null,action:'undo',scope:'round',by_name:me.email,at:now()}));
    M_.forEach(m=>OSU().push({id:OSU().length+1,signing_id:g.id,signer_id:m.signer_id,tap_id:null,mark_id:m.id,action:'undo',scope:'round',by_name:me.email,at:now()}));
    if(['held','complete'].includes(g.status)) g.status='signing'; F_.forEach(x=>Object.assign(x,{finished_at:null,seen_sha256:null})); if(M_.length) voidStaleReopened(g.id,me.email);
    sgEv(g,me.email,'round_reset',{signing_id:g.id,round:g.round_no||1,side:g.side||'purchaser',reason:why,taps:T_.length,changes:M_.length,change_ids:M_.map(m=>m.id),reopened:F_.length}); return {ok:true,taps:T_.length,changes:M_.length,reopened:F_.length}; });
  if(name==='agent_offer_revert_sealed') return sgTry(()=>{ const why=reason(a.p_note,'Say why you are going back (3 to 500 characters)'); const o=PO().find(x=>x.id===a.p_offer); if(!o) throw new Error('No such offer');
    if(OAG().some(x=>x.offer_id===o.id)) throw new Error('The agreement has been made. Talk to the lawyers'); if(OHD().some(h=>h.offer_id===o.id&&h.kind==='withdraw')) throw new Error('This offer was withdrawn, so it stays stopped');
    let h=null; if(a.p_unfreeze===true){ h=OHD().find(x=>x.offer_id===o.id&&x.kind==='freeze'&&!x.lifted_at); if(!h) throw new Error("This offer isn't frozen"); } else if(holdActive(o.id)) throw new Error('The offer is frozen. Unfreeze it and go back in one step');
    let rq=null; if(a.p_request){ rq=ORQ().find(x=>x.id===a.p_request&&x.offer_id===o.id); if(!rq||rq.handled_at||rq.kind!=='revert') throw new Error('There is no open request to go back on this offer'); }
    const det=OSG().filter(g=>g.offer_id===o.id&&['ready','signing','held','complete'].includes(g.status)).sort((x,y)=>String(x.released_at).localeCompare(String(y.released_at))).map(g=>({signing_id:g.id,round:g.round_no||1,side:g.side||'purchaser',method:g.method,
      taps:liveTaps().filter(x=>x.signing_id===g.id).length,changes:liveMarks().filter(m=>m.signing_id===g.id).length,change_ids:liveMarks().filter(m=>m.signing_id===g.id).map(m=>m.id),finished:OSR().filter(x=>x.signing_id===g.id&&x.finished_at&&!x.void_at).length}));
    if(!det.length) throw new Error('Nothing is out for signing, so there is nothing to go back from');
    const n=stopSignings(o.id,null,me.email,('Went back to the last sealed round: '+why).slice(0,300),'cancelled'), doc=ODC().find(x=>x.offer_id===o.id&&x.status==='open'), last=doc?docLast(doc.id):null;
    if(rq) Object.assign(rq,{handled_at:now(),handled_by:me.email,handled_as:'revert'});
    sgEv({property_id:o.property_id,offer_id:o.id},me.email,'round_reverted',{to_round:last?last.doc_round:null,discarded:det,reason:why,request_id:rq?rq.id:null,unfrozen:a.p_unfreeze===true});
    if(h){ Object.assign(h,{lifted_at:now(),lifted_by:me.email,lift_note:('Unfrozen, going back to the last sealed round: '+why).slice(0,500)}); sgEv(h,me.email,'offer_unfrozen',{hold_id:h.id,note:why,reverted:true}); }
    return {ok:true,stopped:n,to_round:last?last.doc_round:null,discarded:det}; });
  if(name==='agent_offer_confirm_hold') return sgTry(()=>{ const o=PO().find(x=>x.id===a.p_offer); if(!o) throw new Error('No such offer'); if(OHD().some(h=>h.offer_id===o.id&&h.kind==='withdraw')) throw new Error('This offer was withdrawn, so no agreement is made');
    const h=OHD().find(x=>x.offer_id===o.id&&x.kind==='freeze'&&!x.lifted_at); if(!h) throw new Error("The offer isn't frozen, so confirm the agreement as usual");
    if(OCH().some(x=>x.offer_id===o.id&&!x.resolved_at)) throw new Error('A confirmation is already held for this offer. Discard it first to hold a new one');
    const c=agreementCheck(o.id,a.p_accepted_at,a.p_date_text,true), row={id:uid(),offer_id:o.id,property_id:o.property_id,document_id:c.doc.id,round_id:c.last.id,hold_id:h.id,accepted_at:a.p_accepted_at,date_text:c.date_text,agreement_date:c.iso,held_by:me.email,held_at:now(),resolved_at:null,resolved_by:null,resolved_as:null,resolve_note:null};
    OCH().push(row); sgEv({property_id:o.property_id,offer_id:o.id},me.email,'agreement_held',{held_id:row.id,document:c.doc.number,round:c.last.doc_round,accepted_at:a.p_accepted_at,date:c.date_text,freeze_id:h.id}); return {id:row.id,round:c.last.doc_round,accepted_at:a.p_accepted_at,date_text:c.date_text}; });
  if(name==='agent_offer_confirm_held') return sgTry(()=>{ const x=OCH().find(y=>y.offer_id===a.p_offer&&!y.resolved_at); if(!x) throw new Error('There is no held confirmation on this offer');
    if(holdActive(a.p_offer)) throw new Error('Unfreeze the offer first. The confirmation stays held until then'); const doc=ODC().find(y=>y.offer_id===a.p_offer&&y.status==='open'), last=doc&&docLast(doc.id);
    if(!last||last.id!==x.round_id) throw new Error('The newest sealed round has changed since you held this. Discard it, then confirm again'); return {id:x.id,accepted_at:x.accepted_at,date_text:x.date_text,round:last.doc_round}; });
  if(name==='agent_offer_confirm_hold_discard') return sgTry(()=>{ const x=OCH().find(y=>y.offer_id===a.p_offer&&!y.resolved_at); if(!x) throw new Error('There is no held confirmation on this offer'); if(String(a.p_note||'').length>500) throw new Error('The note is too long');
    Object.assign(x,{resolved_at:now(),resolved_by:me.email,resolved_as:'discarded',resolve_note:String(a.p_note||'').trim()||null}); sgEv(x,me.email,'agreement_hold_discarded',{held_id:x.id,accepted_at:x.accepted_at,date:x.date_text,note:String(a.p_note||'').trim()||null}); return null; });
  if(name==='agent_offer_link_changes_default') return sgTry(()=>{ if(typeof a.p_on!=='boolean') throw new Error('Choose yes or no'); OSET().link_changes_default=a.p_on; OSET().updated_by=me.email; return null; });
  if(name==='agent_offer_negotiation_setting') return sgTry(()=>{ if(typeof a.p_resign_every_round!=='boolean') throw new Error('Choose yes or no'); OSET().resign_every_round=a.p_resign_every_round; OSET().updated_by=me.email; return null; });
  return bad('unknown rpc '+name); }
// ── presentation and counteroffers (mirrors migrations/024_offer_negotiation.sql) ──
const ODC=()=>(DB.offer_documents||=[]), OAG=()=>(DB.offer_agreements||=[]);
const sgAllPlaces=g=>g.places.concat(liveReviews().filter(r=>r.signing_id===g.id).flatMap(r=>r.places));
const sgMarksOf=gid=>liveMarks().filter(m=>m.signing_id===gid).map(m=>Object.assign({id:m.id,kind:m.kind,page:m.page,geometry:m.geometry,target:m.target,by:m.by_name,at:m.at},m.ink_png?{ink:m.ink_png}:{}));
const docLast=docId=>ORN().filter(r=>r.document_id===docId).sort((a,b)=>b.doc_round-a.doc_round)[0];
function docLayers(docId,upto){ return ORN().filter(r=>r.document_id===docId&&r.doc_round<=upto).sort((a,b)=>a.doc_round-b.doc_round).map(r=>{ const g=OSG().find(x=>x.id===r.signing_id);
  return {round_id:r.id,number:r.number,doc_round:r.doc_round,side:r.side,signing_id:g.id,sha256:r.sha256,locked_at:r.locked_at,changes:r.changes,places:sgAllPlaces(g),
    taps:liveTaps().filter(t=>t.signing_id===g.id).map(t=>({place_id:t.place_id,signer:OSR().find(s=>s.id===t.signer_id).position})),
    signers:OSR().filter(s=>s.signing_id===g.id&&!s.void_at).sort((x,y)=>x.position-y.position).map(s=>Object.assign({position:s.position,name:s.name,sig_png:sgInk(s).sig_png,init_png:sgInk(s).init_png},s.id_sighted?{id_sighted:s.id_sighted,id_checked_at:idCheckedAt(s)}:{},noIdAt(s)?{no_id_check_at:noIdAt(s)}:{})),marks:sgMarksOf(g.id)}; }); }
function stopSignings(oid,docId,actor,reason,status){ let n=0; const st=status||'cancelled'; OSG().filter(g=>g.offer_id===oid&&['ready','signing','held','complete'].includes(g.status)&&(!docId||g.document_id===docId)).forEach(g=>{
  OSR().filter(s=>s.signing_id===g.id&&!s.void_at).forEach(s=>Object.assign(s,{void_at:now(),token_hash:null,session_hash:null,code_hash:null})); g.status=st;
  sgEv(g,actor,st==='withdrawn'?'sign_withdrawn':'sign_cancelled',{signing_id:g.id,round:g.round_no||1,side:g.side||'purchaser',method:g.method,links_sent:!!g.sent_at,reason}); n++; }); return n; }
function docClose(oid,actor,reason){ const doc=ODC().find(x=>x.offer_id===oid&&x.status==='open'); if(!doc) return null; Object.assign(doc,{status:'closed',closed_at:now(),closed_by:actor,close_reason:String(reason).slice(0,500)}); return doc.number; }
// the change's rectangle as the database works it out (typed words allowed 0.62 of the size a letter), and the gap to a place
function chgRect(kind,g){ if(kind==='insert') return {x:g.x,y:g.y-2,w:Math.max(8,String(g.text||'').length*(g.size||9)*0.62),h:(g.size||9)+4}; return window.SIGN.markRect({kind,geometry:g}); }
const gapOf=(p,r)=>Math.hypot(Math.max(0,r.x-(p.x+p.w),p.x-(r.x+r.w)),Math.max(0,r.y-(p.y+p.h),p.y-(r.y+r.h)));
function datePlaceOf(draftId){ const d=(DB.offer_drafts||[]).find(x=>x.id===draftId), m=d&&(DB.offer_blank_maps||[]).find(x=>x.id===d.map_id); return m?((m.places||[]).find(x=>x.id==='date')||(m.places||[]).find(x=>x.kind==='date')||null):null; }
// whose own phone or email some typed words hold (offer_private_hit)
// the parties as the agreement names them, for the vendors' screen (offer_parties)
function offerParties(o){ const d=(o&&o.details)||{}, lw=d.lawyer||{}; return {purchasers:(d.purchasers||[]).map(q=>[q.first,q.last].map(x=>String(x||'').trim()).join(' ').trim()),entity:String(d.entity||'').trim()||null,lawyer:{firm:lw.firm||null,person:lw.person||null,email:lw.email||null,phone:lw.phone||null},chattels:d.chattels_listed||[],chattels_add:d.chattels_add||[],chattels_exclude:d.chattels_exclude||[]}; }
function privateHit(o,text){ const X=window.DRAFT, ags=(DB.agreements||[]).filter(g=>g.property_id===o.property_id).map(g=>g.id), list=[{who:'a purchaser',email:(o.details||{}).email,phone:(o.details||{}).phone}].concat(((o.details||{}).purchasers||[]).map(q=>({who:'a purchaser',email:q.email,phone:q.phone})),
  (DB.property_people||[]).filter(pp=>pp.property_id===o.property_id).map(pp=>({who:'a vendor',email:pp.email,phone:pp.phone})), (DB.agreement_people||[]).filter(ap=>ags.includes(ap.agreement_id)).map(ap=>({who:'a vendor',email:ap.email,phone:ap.phone}))); return X.holdsOwn(text,X.ownContacts(list)); }
const SIDE_PEOPLE=(o,doc)=>doc&&docLast(doc.id).side==='purchaser'?(DB.property_people||[]).filter(pp=>pp.property_id===o.property_id&&(pp.role||'owner')==='owner').sort((x,y)=>(x.position||0)-(y.position||0)).map(pp=>({name:String(pp.legal_name||'').replace(/\s+/g,' ').trim(),email:String(pp.email||'').trim().toLowerCase()||null,person:pp.id}))
  :OSR().filter(s=>s.signing_id===ORN().find(r=>r.document_id===doc.id&&r.doc_round===1).signing_id&&!s.void_at).sort((x,y)=>x.position-y.position).map(s=>({name:s.name,email:s.email,person:null}));
function roundPresent(a,me){ if(!['in_person','link'].includes(a.p_method)) throw new Error('Choose in person or by link'); const o=PO().find(x=>x.id===a.p_offer); if(!o) throw new Error('No such offer');
  if(holdActive(o.id)) throw new Error('This offer is frozen or withdrawn, so nothing is presented. Unfreeze it first; a withdrawn offer is never presented again');
  if(['withdrawn','lapsed','declined'].includes(o.status)) throw new Error('This offer has been withdrawn or has lapsed'); if(OAG().some(x=>x.offer_id===o.id)) throw new Error('The agreement has been made');
  const doc=ODC().find(x=>x.offer_id===o.id&&x.status==='open'); if(!doc&&ODC().some(x=>x.offer_id===o.id&&x.status==='closed')) throw new Error('The last document was closed (withdrawn, declined or for a fresh copy). Correct the offer, re-draft it, and have the purchasers sign a fresh copy first');
  if(!doc) throw new Error('Lock Round 1 first: the purchasers sign the offer before it goes to the vendors'); const last=docLast(doc.id);
  if(a.p_checked!==true) throw new Error(`Tick that you have looked at Round ${last.doc_round} first`);
  if(last.doc_round>1&&!last.changes&&!last.outstanding.length) throw new Error(`Round ${last.doc_round} accepted everything with nothing changed. Confirm the agreement instead`);
  const side=last.side==='purchaser'?'vendor':'purchaser', ex=OSG().find(g=>g.draft_id===doc.draft_id&&g.round_no===last.doc_round+1&&!['cancelled','withdrawn'].includes(g.status)); if(ex) return {id:ex.id,existing:true};
  // a side's later round: the same people as its newest locked round, in the same order; the vendors refused if the owners changed
  const prev=ORN().filter(r=>r.document_id===doc.id&&r.side===side).sort((x,y)=>y.doc_round-x.doc_round)[0];
  let ppl; if(prev){ ppl=OSR().filter(x=>x.signing_id===prev.signing_id&&!x.void_at).sort((x,y)=>x.position-y.position).map(x=>{ const pp=(DB.property_people||[]).find(q=>q.id===x.person_id); return {name:x.name,email:(pp&&String(pp.email||'').trim().toLowerCase())||x.email,person:x.person_id}; });
    if(side==='vendor'){ const own=(DB.property_people||[]).filter(pp=>pp.property_id===o.property_id&&(pp.role||'owner')==='owner').map(pp=>pp.id).sort().join(), was=ppl.map(x=>x.person).sort().join(); if(own!==was) throw new Error(`The owners on the property have changed since Round ${prev.doc_round}. Start a fresh copy, so the right people sign`); } }
  else ppl=SIDE_PEOPLE(o,doc);
  const base=OSG().find(g=>g.id===last.signing_id), n=ppl.length; if(ppl.some(x=>!x.name)) throw new Error("Add each vendor's legal name on the property first");
  if(n<1||n>12) throw new Error(`There need to be 1 to 12 people to sign (now ${n})`);
  if(a.p_method==='link'){ ppl.forEach(x=>{ if(!x.email||!/^[^@\s<>"]+@[^@\s<>"]+\.[^@\s<>"]+$/.test(x.email)) throw new Error(`${x.name} has no email to send a link to. Add it, or sign in person`); }); if(new Set(ppl.map(x=>x.email)).size!==n) throw new Error('Two people have the same email. Each needs their own to sign by link'); }
  const first=!prev, pl=a.p_places||[], resign=!!OSET().resign_every_round;
  if(!sgPlacesOk(pl,base.pages,n,first)||((first||resign)&&ppl.some((_,i)=>!pl.some(p=>p.signer===i+1&&p.kind==='signature'&&p.why==='block')))) throw new Error('Please check the signing places: everyone signs'+(first?', and initials the foot of every page':''));
  liveMarks().filter(m=>m.signing_id===last.signing_id&&!isOwnK(m.kind)).forEach(m=>ppl.forEach((_,i)=>{ if(!pl.some(p=>p.id===`chg:${m.id}:s${i+1}`&&p.why==='change'&&p.kind==='initial')) throw new Error(`Please check the signing places: everyone initials each change made in Round ${last.doc_round}`); }));
  const docSigns=ORN().filter(r=>r.document_id===doc.id).map(r=>r.signing_id);
  pl.filter(p=>p.why==='change').forEach(p=>{ const m=liveMarks().find(k=>k.id===p.ref&&docSigns.includes(k.signing_id)); if(!m||p.page!==m.page||gapOf(p,chgRect(m.kind,m.geometry))>60) throw new Error('Please check the signing places: initials for a change go beside it'); });
  const g={id:uid(),offer_id:o.id,property_id:o.property_id,draft_id:doc.draft_id,draft_sha256:doc.draft_sha256,method:a.p_method,pages:base.pages,places:JSON.parse(JSON.stringify(pl)),places_sha256:shaS(JSON.stringify(pl)),cca_pages:[],status:'ready',round_no:last.doc_round+1,side,document_id:doc.id,base_round_id:last.id,link_changes:(a.p_link_changes!=null?!!a.p_link_changes:OSET().link_changes_default===true),released_by:me.email,released_at:now(),sent_at:null,held_at:null,completed_at:null,locked_at:null,replaced_at:null,replaced_by:null};
  chattelsCheck(g); ownClearCheck(g.places,doc.id); OSG().push(g); ppl.forEach((x,i)=>OSR().push({id:uid(),signing_id:g.id,position:i+1,name:x.name.slice(0,250),email:x.email,person_id:x.person,token_hash:null,link_sent_at:null,link_expires_at:null,code_hash:null,code_expires_at:null,code_tries:0,codes_sent:0,codes_window_at:null,session_hash:null,session_expires_at:null,opened_at:null,verified_at:null,consent_at:null,sig_png:null,init_png:null,marks_at:null,id_sighted:null,witnessed_by:null,finished_at:null,seen_sha256:null,user_agent:null,net_hash:null,void_at:null}));
  sgEv(g,me.email,'round_presented',{signing_id:g.id,document:doc.number,round:g.round_no,side,method:a.p_method,checked_round:last.doc_round,checked_sha256:last.sha256,signers:n,places:pl.length,places_sha256:g.places_sha256,note:String(a.p_note||'').trim().slice(0,300)||null,link_changes:g.link_changes});
  return {id:g.id,existing:false,round:g.round_no,side,link_changes:g.link_changes}; }
// a change (offer_sign_do_change): Round 2 on, by a signer of the countering side, with everyone's initials beside it
function sgChange(s,a){ const g=sgReady(s,true); if((g.round_no||1)<2) throw new Error('Changes are made when the offer is answered, from Round 2 on'); if(!s.consent_at) throw new Error('Agree to sign electronically first');
  const id=a.p_id; if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id||'')||OSM().some(m=>m.id===id)) throw new Error('Please try that again');
  if(OSM().filter(m=>m.signer_id===s.id&&Date.parse(m.at)>Date.now()-36e5).length>=30) throw new Error('You have made a lot of changes in the last hour. Please call Tim on 027 562 7207');
  if(!(a.p_page>=1&&a.p_page<=g.pages.length)) throw new Error("That page isn't in the document"); const [w,h]=g.pages[a.p_page-1], geo=a.p_geometry||{};
  const shapeOk=a.p_kind==='insert'?(typeof geo.text==='string'&&geo.text.trim().length>=1&&geo.text.length<=300&&geo.text===geo.text.trim()&&!/[\u0001-\u001F\u007F]/.test(geo.text)&&geo.x>=0&&geo.x<=w&&geo.y>=0&&geo.y<=h&&geo.size>=6&&geo.size<=14)
    :['note','strike','cross','reinstate'].includes(a.p_kind)&&window.SIGN.markOk({kind:a.p_kind,geometry:geo,target:a.p_kind==='reinstate'?a.p_target||'x':null},{w,h});
  if(!shapeOk) throw new Error("That change doesn't sit on the page");
  if(a.p_kind==='reinstate'){ const docSigns=ORN().filter(r=>r.document_id===g.document_id).map(r=>r.signing_id).concat(g.id), t=liveMarks().find(m=>m.id===a.p_target&&docSigns.includes(m.signing_id));
    if(!t||!['strike','cross'].includes(t.kind)) throw new Error('Choose a line or crossed-out box to reinstate'); if(liveMarks().some(m=>m.target===t.id&&m.kind==='reinstate')) throw new Error('That has already been reinstated'); }
  else if(a.p_target) throw new Error('Only a reinstatement points at another change');
  const rc=chgRect(a.p_kind,geo), dp=datePlaceOf(g.draft_id);
  if(dp&&dp.page===a.p_page&&window.SIGN.overlap({x:dp.x,y:dp.y-2,w:dp.w||100,h:(dp.h||10)+2},rc)>0) throw new Error('That is where the date goes once the agreement is made. Make the change somewhere else');
  if(a.p_kind==='insert'){ const who=privateHit(PO().find(x=>x.id===g.offer_id),geo.text); if(who) throw new Error(`Those words hold ${who}'s own phone or email, so they can't go on the agreement. Only the lawyers' details go on it`); }
  // 024: a new further term's number must be free in this agreement (above term_last and retired numbers, not taken in this document)
  if(a.p_kind==='insert'&&/^\s*\d{1,3}(\.0|\.)\s/.test(geo.text||'')){ const num=t=>+(/^\s*(\d{1,3})/.exec(t)[1]), tn=num(geo.text), dr=DB.offer_drafts.find(x=>x.id===g.draft_id)||{}, E=dr.edits||{}, ret=(E.retired_numbers||[]).map(Number);
    const docSigs=new Set([g.id].concat((DB.offer_rounds||[]).filter(r=>r.document_id===g.document_id).map(r=>r.signing_id)));
    const used=liveMarks().filter(m=>m.kind==='insert'&&docSigs.has(m.signing_id)&&/^\s*\d{1,3}(\.0|\.)\s/.test((m.geometry||{}).text||'')).map(m=>num(m.geometry.text));
    const base=Math.max(+E.term_last||0,...ret,0), top_=Math.max(base,...used,0);
    if(tn<=base||used.includes(tn)||tn>top_+1){ let nx=top_+1; while(ret.includes(nx)) nx++; const st=/^\s*\d{1,3}\.0\s/.test(geo.text)?'.0':'.'; throw new Error(`Further term ${tn}${st} is already taken or out of order in this agreement. The next free number is ${nx}${st}`); } }
  const n=OSR().filter(x=>x.signing_id===g.id&&!x.void_at).length, pl=a.p_places||[];
  if(!sgPlacesOk(pl,g.pages,n,false)||pl.length!==n||pl.some(x=>x.why!=='change'||x.kind!=='initial'||x.ref!==id||x.id!==`chg:${id}:s${x.signer}`)) throw new Error('Everyone on your side initials each change once');
  if(pl.some(x=>x.page!==a.p_page||gapOf(x,rc)>60)) throw new Error("Each person's initials go beside the change, on its page");
  { const m={id,signing_id:g.id,signer_id:s.id,by_name:s.name,kind:a.p_kind,page:a.p_page,geometry:geo,target:a.p_kind==='reinstate'?a.p_target:null,at:now(),ink_png:null}; markPlaceGuard(g,s,m); OSM().push(m); }   // 029: typed words clear of others' places
  OSV().push({id:OSV().length+1,signing_id:g.id,marks:[id],places:JSON.parse(JSON.stringify(pl)),places_sha256:shaS(JSON.stringify(pl)),kind:'change',reviewed_by:null,changed_by:s.name,at:now()});
  const back=OSR().filter(x=>x.signing_id===g.id&&x.finished_at&&!x.void_at&&x.id!==s.id).sort((x,y)=>x.position-y.position).map(x=>({id:x.id,position:x.position,name:x.name,email:g.method==='link'?x.email:null}));
  let re=0; OSR().filter(x=>x.signing_id===g.id&&x.finished_at&&!x.void_at).forEach(x=>{ x.finished_at=null; x.seen_sha256=null; re++; });
  sgEv(g,s.name,'round_change',{signing_id:g.id,round:g.round_no,side:g.side,mark_id:id,kind:a.p_kind,page:a.p_page,signer:s.position,target:a.p_target||null,text:a.p_kind==='insert'?geo.text:null,reopened:re}); return {id,reopened:re,reopened_signers:back,by:s.name,method:g.method,side:g.side,round:g.round_no,address:(PT().find(x=>x.id===g.property_id)||{}).address}; }
// offer_agreement_check
function agreementCheck(oid,acc,dateText,ignoreFreeze){ const o=PO().find(x=>x.id===oid); if(!o) throw new Error('No such offer'); if(OAG().some(x=>x.offer_id===oid)) throw new Error('The agreement has already been made');
  if(['withdrawn','lapsed','declined'].includes(o.status)) throw new Error('This offer has been withdrawn or has lapsed'); if(holdActive(oid)&&!(ignoreFreeze&&!OHD().some(h=>h.offer_id===oid&&h.kind==='withdraw'))) throw new Error('This offer is frozen or withdrawn, so no agreement is made while it is'); const doc=ODC().find(x=>x.offer_id===oid&&x.status==='open'); if(!doc) throw new Error('There is no open document');
  const last=docLast(doc.id); if(last.doc_round<2) throw new Error('Both sides sign before the agreement is made'); if(last.changes>0) throw new Error(`Round ${last.doc_round} changed the document, so the other side answers it first`);
  if(last.outstanding.length) throw new Error(`Something is still outstanding on Round ${last.doc_round}`);
  if(OSG().some(g=>g.document_id===doc.id&&g.round_no>last.doc_round&&['ready','signing','held','complete'].includes(g.status))) throw new Error('A newer round is out for signing. Stop it first');
  const iso=window.NEGO.parseFullDate(String(dateText||'').trim()); if(!/^([1-9]|[12][0-9]|3[01]) [A-Z][a-z]+ 20[0-9]{2}$/.test(String(dateText||'').trim())||!window.NEGO.MONTHS.includes(String(dateText).trim().split(' ')[1])) throw new Error('Type the date in full with the month name, for example 24 November 2026');
  if(!iso) throw new Error("That date isn't a real day"); const first=ORN().filter(r=>r.document_id===doc.id).map(r=>r.locked_at).sort()[0];
  const nzDay=t=>new Date(t).toLocaleDateString('en-CA',{timeZone:'Pacific/Auckland'});
  const fin=OSR().filter(s=>s.signing_id===last.signing_id&&s.finished_at).map(s=>s.finished_at).sort().pop(); if(!acc||Date.parse(acc)>Date.now()+3e5||Date.parse(acc)<Date.parse(fin)-6e4) throw new Error('The time acceptance was communicated needs to be after the last signature and not in the future');
  if(iso>nzDay(Date.now())||iso<nzDay(acc)) throw new Error('The agreement date needs to be from the day acceptance was communicated to today'); void first;
  if(!datePlaceOf(doc.draft_id)) throw new Error("The agreement blank has no date place, so the date can't be added. Add it to the places on the blank first");
  return {doc,last,iso,date_text:String(dateText).trim()}; }
// the stored files survive a reload (a purchaser's link opens in a new page): kept in localStorage as base64
function blobsLoad(){ try{ const m=JSON.parse(localStorage.getItem('mockBlobs')||'{}'); const B=(window.__repoBlobs||={}); Object.entries(m).forEach(([p,v])=>{ if(!B[p]){ const b=atob(v.b64), u=new Uint8Array(b.length); for(let i=0;i<b.length;i++) u[i]=b.charCodeAt(i); B[p]=new Blob([u],{type:v.mime}); } }); }catch(_){} }
async function blobKeep(p,blob){ if(blob.size>3e6) return; const u=new Uint8Array(await blob.arrayBuffer()); let s=''; for(let i=0;i<u.length;i+=0x8000) s+=String.fromCharCode(...u.subarray(i,i+0x8000));
  try{ const m=JSON.parse(localStorage.getItem('mockBlobs')||'{}'); m[p]={mime:blob.type||'application/pdf',b64:btoa(s)}; localStorage.setItem('mockBlobs',JSON.stringify(m)); }catch(_){} }
blobsLoad();
const hex=buf=>Array.from(new Uint8Array(buf),x=>x.toString(16).padStart(2,'0')).join('');
const pdfLibLoad=()=>window.PDFLib?Promise.resolve(window.PDFLib):new Promise((res,rej)=>{ const s=document.createElement('script'); s.src='https://cdn.jsdelivr.net/npm/pdf-lib@1.17.1/dist/pdf-lib.min.js'; s.onload=()=>res(window.PDFLib); s.onerror=rej; document.head.appendChild(s); });
async function sgLock(sid,actor){ if(localStorage.getItem('mockLockFail')==='1') throw new Error('storage down');   // localStorage mockLockFail = '1': making the round fails
  const g=OSG().find(x=>x.id===sid); if(!g) throw new Error('No such signing'); const ex=ORN().find(r=>r.signing_id===g.id); if(ex) return {number:ex.number,round:ex.doc_round,sha256:ex.sha256,existing:true};
  if(g.status!=='complete') throw new Error('Not everyone has finished signing'); const w=sgCurrent(g); if(w) throw new Error(w);
  const round=g.round_no||1, side=g.side||'purchaser'; let doc=g.document_id?ODC().find(x=>x.id===g.document_id):null;
  if(round===1){ if(ODC().some(x=>x.offer_id===g.offer_id&&['open','agreed'].includes(x.status))) throw new Error('This offer already has a signed Round 1'); }
  else { const last=docLast(doc.id); if(!last||last.id!==g.base_round_id||last.doc_round!==round-1) throw new Error("This round no longer answers the newest round, so it wasn't locked"); }
  const d=DB.offer_drafts.find(x=>x.id===g.draft_id), o=PO().find(x=>x.id===g.offer_id), p=PT().find(x=>x.id===g.property_id), bl=(window.__repoBlobs||{})[d.path]; if(!bl) throw new Error('The approved draft could not be read');
  const draft=new Uint8Array(await bl.arrayBuffer()); if(hex(await crypto.subtle.digest('SHA-256',draft))!==d.sha256) throw new Error("The approved draft doesn't match its fingerprint, so the round wasn't made. Tim will look into it.");
  const signers=OSR().filter(s=>s.signing_id===g.id&&!s.void_at).sort((a,b)=>a.position-b.position), places=sgAllPlaces(g);
  const LT=liveTaps(), taps=LT.filter(t=>t.signing_id===g.id).map(t=>({place_id:t.place_id,signer:OSR().find(s=>s.id===t.signer_id).position,at:t.at}));
  const marks=liveMarks().filter(m=>m.signing_id===g.id).map(m=>Object.assign(m.ink_png?{ink:m.ink_png}:{},{id:m.id,kind:m.kind,page:m.page,geometry:m.geometry,target:m.target,by:m.by_name,at:m.at,reviewed_at:(liveReviews().find(r=>r.signing_id===g.id&&(r.kind||'review')==='review'&&r.marks.includes(m.id))||{}).at||null}));
  const n=(ORN().filter(r=>r.offer_id===g.offer_id).map(r=>r.number).sort((a,b)=>b-a)[0]||0)+1;
  const record={address:p.address,offer_ref:o.buyer_ref,round,draft:{number:d.number,sha256:d.sha256},places_sha256:g.places_sha256,made_at:now(),
    signers:signers.map(s=>Object.assign({name:s.name,method:g.method,verified_at:s.verified_at,witnessed_by:s.witnessed_by,id_sighted:s.id_sighted,consent_at:s.consent_at,receipts:OSC().filter(r=>r.signer_id===s.id).map(r=>({guide:r.guide,version:r.version,sha256:r.sha256,pages:r.pages,at:r.at})),
      first_tap:LT.filter(t=>t.signer_id===s.id).map(t=>t.at).sort()[0],last_tap:LT.filter(t=>t.signer_id===s.id).map(t=>t.at).sort().slice(-1)[0],finished_at:s.finished_at,places:sgRequired(g,s.position).length,ua:s.user_agent,net:s.net_hash,seen_sha256:s.seen_sha256},idCheckedAt(s)?{id_checked_at:idCheckedAt(s)}:{},noIdAt(s)?{no_id_check_at:noIdAt(s)}:{})),
    marks:marks.map(m=>Object.assign({kind:m.kind,page:m.page,by:m.by,at:m.at,reviewed_at:m.reviewed_at},['strike','insert'].includes(m.kind)&&(m.geometry||{}).text?{text:m.geometry.text}:{})),replaced:OSG().filter(x=>x.offer_id===g.offer_id&&x.status==='replaced').map(x=>({number:DB.offer_drafts.find(y=>y.id===x.draft_id).number,at:x.replaced_at}))};
  const L=await pdfLibLoad(); let r, lifted=[], outstanding=[], formed=false; const chg=marks.filter(m=>!isOwnK(m.kind)), own=marks.filter(m=>isOwnK(m.kind));
  if(round===1) r=await window.SIGN.renderRound(L,draft,{places,taps,signers:signers.map(s=>Object.assign({},s,sgInk(s))),marks,record,title:'Round 1 (signed by the purchasers): '+p.address});
  else { const NG=window.NEGO, earlier=docLayers(doc.id,round-1), cur={doc_round:round,number:n,side,signing_id:g.id,places,taps,signers:signers.map(s=>({position:s.position,name:s.name,sig_png:sgInk(s).sig_png,init_png:sgInk(s).init_png})),marks};
    const all=earlier.concat([cur]), st=NG.standing(all), sides={}; all.forEach(x=>{ sides[x.side]=x.signers.map(s=>({position:s.position,name:s.name})); });
    lifted=st.lifted.filter(x=>x.by_round===round).map(x=>({side:x.side,signer:x.signer,who:x.who,kind:x.kind,why:x.why,page:x.page,round:x.round,by:x.by})); outstanding=NG.outstanding(st,sides);
    formed=!chg.length&&!outstanding.length&&Object.keys(sides).length===2; const base=earlier[earlier.length-1];
    const title=`Round ${round} (signed by the ${side==='vendor'?'vendors':'purchasers'}): `+p.address;
    Object.assign(record,{number:n,document:doc.number,side,base:{round:base.doc_round,sha256:base.sha256},link_changes:g.link_changes==null?null:!!g.link_changes,changes:chg.map(m=>({kind:m.kind,page:m.page,by:m.by,at:m.at,text:m.kind==='insert'||m.kind==='strike'?(m.geometry||{}).text||undefined:undefined})),...(own.length?{own:own.map(m=>({kind:m.kind,page:m.page,by:m.by,at:m.at}))}:{}),lifted,outstanding:outstanding.length});
    r=await NG.renderWorking(L,draft,{ink:st.ink,changes:st.changes,own:st.own,lines:NG.roundLines(record),title}); Object.assign(record,{title,draw_version:NG.DRAW_VERSION,check:{lifted,outstanding}}); }
  const sha=hex(await crypto.subtle.digest('SHA-256',r.bytes)), path=`properties/${g.property_id}/docs/offer-round-${g.offer_id}-${n}-${sha.slice(0,12)}.pdf`, blob=new Blob([r.bytes],{type:'application/pdf'});
  SO()[path]={size:blob.size,mime:'application/pdf'}; (window.__repoBlobs||={})[path]=blob; await blobKeep(path,blob);
  (DB.offer_file_hashes||=[]).push({path,sha256:sha,size_bytes:blob.size,confirmed_by:actor,confirmed_at:now()});
  if(round===1){ doc={id:uid(),offer_id:g.offer_id,property_id:g.property_id,number:ODC().filter(x=>x.offer_id===g.offer_id).length+1,draft_id:g.draft_id,draft_sha256:g.draft_sha256,status:'open',opened_at:now(),closed_at:null,closed_by:null,close_reason:null,agreed_at:null}; ODC().push(doc); }
  sgEv(g,actor,'round_locked',{signing_id:g.id,number:n,document:doc.number,round,side,changes:chg.length,sha256:sha,draft_sha256:g.draft_sha256,places_sha256:g.places_sha256,path,lifted:lifted.length,outstanding:outstanding.length});
  const ev=OE()[OE().length-1]; ORN().push({id:uid(),offer_id:g.offer_id,property_id:g.property_id,signing_id:g.id,number:n,draft_id:g.draft_id,draft_sha256:g.draft_sha256,places_sha256:g.places_sha256,path,sha256:sha,size_bytes:blob.size,execution:record,chain_last:ev.hash,locked_by:actor,locked_at:now(),
    document_id:doc.id,doc_round:round,side,base_round_id:g.base_round_id||null,changes:chg.length,lifted,outstanding});
  g.status='locked'; g.locked_at=now(); if(round>1&&chg.length&&['received','countered'].includes(o.status)) o.status='countered';
  // Tim alone, once per submitted round, with who, what changed and the round's portal address (024; src/mail-core.js roundNotice)
  { const nt=window.MAIL.roundNotice({side:side||'purchaser',round,address:p.address,signers:signers.map(x=>x.name),changes:chg.map(m=>({kind:m.kind,page:m.page,text:(m.geometry||{}).text,by:m.by||m.by_name})),portalUrl:`https://portal.dunnerstunner.co.nz/properties/${g.property_id}/offers/${g.offer_id}/signing/${g.id}`});
    try{ sgMail('offer_round_locked','tim',{subject:nt.subject,body:nt.body,formed,round,signing_id:g.id}); }catch(_){} } save(); return {number:n,round,sha256:sha,existing:false,formed}; }
// the agreed copy (the edge function's "agree"): every round's layers, nothing outstanding, the date Tim typed at the top
async function sgAgree(b,me){ const c=agreementCheck(b.offer_id,b.accepted_at,b.date_text), o=PO().find(x=>x.id===b.offer_id), p=PT().find(x=>x.id===o.property_id), NG=window.NEGO;
  const layers=docLayers(c.doc.id,c.last.doc_round), st=NG.standing(layers), sides={}; layers.forEach(x=>{ sides[x.side]=x.signers.map(s=>({position:s.position,name:s.name})); });
  if(NG.outstanding(st,sides).length) throw new Error("Something is still outstanding, so the agreement can't be confirmed yet.");
  const d=DB.offer_drafts.find(x=>x.id===c.doc.draft_id), bl=(window.__repoBlobs||{})[d.path], draft=new Uint8Array(await bl.arrayBuffer());
  const map=(DB.offer_blank_maps||[]).find(x=>x.id===d.map_id)||{}, dp=(map.places||[]).find(x=>x.id==='date')||(map.places||[]).find(x=>x.kind==='date')||null;
  const rounds=ORN().filter(r=>r.offer_id===o.id).sort((a,z)=>a.number-z.number).map(r=>({number:r.number,document:(ODC().find(x=>x.id===r.document_id)||{}).number,round:r.doc_round,side:r.side,changes:r.changes,sha256:r.sha256,locked_at:r.locked_at}));
  if(!dp) throw new Error("The agreement blank has no date place, so the date can't be added. Add it to the places on the blank first.");
  const record={address:p.address,offer_ref:o.buyer_ref,date_text:c.date_text,accepted_at:b.accepted_at,confirmed_by:'Tim McGuire',made_at:now(),document:c.doc.number,round:c.last.doc_round,rounds,base:{round:c.last.doc_round,sha256:c.last.sha256},draw_version:NG.DRAW_VERSION};
  { const idc=layers.flatMap(L=>(L.signers||[]).filter(s=>s.id_checked_at||s.no_id_check_at).map(s=>s.no_id_check_at?{round:L.doc_round,who:s.name,none:true,at:s.no_id_check_at}:{round:L.doc_round,who:s.name,id_sighted:s.id_sighted,at:s.id_checked_at})); if(idc.length) record.id_checks=idc; }   // 029
  const L=await pdfLibLoad(), r=await NG.renderWorking(L,draft,{ink:st.ink,changes:st.changes,own:st.own,lines:NG.agreementLines(record),date:{text:c.date_text,place:dp},title:'Agreement: '+p.address});
  const sha=hex(await crypto.subtle.digest('SHA-256',r.bytes)), path=`properties/${o.property_id}/docs/offer-agreement-${o.id}-${sha.slice(0,12)}.pdf`, blob=new Blob([r.bytes],{type:'application/pdf'});
  SO()[path]={size:blob.size,mime:'application/pdf'}; (window.__repoBlobs||={})[path]=blob; await blobKeep(path,blob); (DB.offer_file_hashes||=[]).push({path,sha256:sha,size_bytes:blob.size,confirmed_by:me.email,confirmed_at:now()});
  sgEv({property_id:o.property_id,offer_id:o.id},me.email,'agreement_formed',{document:c.doc.number,round:c.last.doc_round,number:c.last.number,date:c.date_text,accepted_at:b.accepted_at,sha256:sha,path});
  // the agreed terms (offer_agreed_terms): the offer as drafted and every change made, for later phases to read from here
  const pl=d.placed||[], docSigns=ORN().filter(r=>r.document_id===c.doc.id).map(r=>r.signing_id), dep=(map.places||[]).find(x=>x.id==='deposit');
  const terms={price:d.details.price,settlement:d.details.settlement,conditions:d.details.conditions,kiwisaver:d.details.kiwisaver,lawyer_approval:d.details.lawyer_approval,
    as_drafted:Object.fromEntries(pl.filter(x=>['price','deposit','settlement','purchaser'].includes(x.id)||/^[cd]_/.test(x.id)).map(x=>[x.id,x.text!=null?x.text:x.value!=null?x.value:null])),deposit_printed:dep?dep.printed||null:null,
    further_terms:(pl.find(x=>x.id==='further_terms')||{}).terms||null,
    changes:liveMarks().filter(m=>docSigns.includes(m.signing_id)&&!isOwnK(m.kind)).map(m=>{ const g=OSG().find(x=>x.id===m.signing_id); return {round:g.round_no,side:g.side,kind:m.kind,page:m.page,text:m.geometry.text||null,by:m.by_name,at:m.at}; }).sort((x,y)=>x.round-y.round||(x.at<y.at?-1:1)),
    note:'Where a change made in the negotiation alters a term above, the change governs. Read with the signed rounds.'};
  const ev=OE()[OE().length-1]; OAG().push({id:uid(),offer_id:o.id,property_id:o.property_id,document_id:c.doc.id,round_id:c.last.id,path,sha256:sha,size_bytes:blob.size,agreement_date:c.iso,date_text:c.date_text,accepted_at:b.accepted_at,record,chain_last:ev.hash,confirmed_by:me.email,locked_at:now(),round_sha256:c.last.sha256,draw_version:NG.DRAW_VERSION,terms});
  holdSettle(o.id,'agreed',me.email,OAG()[OAG().length-1]);   // 026: offer_confirm_hold_settle
  Object.assign(c.doc,{status:'agreed',agreed_at:now()}); Object.assign(o,{status:'accepted',status_at:b.accepted_at,status_by:me.email}); save();
  // Offers fixes 2: Tim alone is emailed the locked dated copy at once (mirrors fn/offer_sign_handler.ts agreedNotice)
  let emailed=null; try{ agreedNoticeMock(o.id,false); emailed=true; }catch(_){ emailed=false; } save(); return {sha256:sha,existing:false,property_id:o.property_id,emailed}; }
// the email to Tim (src/mail-core.js agreedNotice) from the same data offer_agreed_notice_material (025) gives the function; nothing is sent
function agreedNoticeMock(oid,again){ const ag=OAG().find(x=>x.offer_id===oid); if(!ag) throw new Error("The agreement hasn't been made yet."); const o=PO().find(x=>x.id===oid), p=PT().find(x=>x.id===o.property_id);
  const doc=ODC().find(x=>x.id===ag.document_id), rd=ORN().find(x=>x.id===ag.round_id), layers=docLayers(doc.id,rd.doc_round), d=DB.offer_drafts.find(x=>x.id===doc.draft_id), pp=(d.placed||[]).find(x=>x.id==='price');
  const names=side=>((layers.filter(L=>L.side===side).sort((a,z)=>z.doc_round-a.doc_round)[0]||{}).signers||[]).map(x=>x.name), labels={}; ((ag.terms||{}).conditions||[]).forEach(c=>{ const i=window.OFFERS.condInfo(c.key); labels[c.key]=(i&&i.label)||c.key; });
  const dh=(DB.offer_deposit_holders||[]).filter(x=>x.offer_id===oid).sort((a,z)=>z.id-a.id)[0], big=localStorage.getItem('mockAgreedBig')==='1';
  const nt=window.MAIL.agreedNotice({address:p.address,agreement:ag,purchasers:names('purchaser'),vendors:names('vendor'),terms:ag.terms||{},layers,priceBoxes:pp?(pp.boxes&&pp.boxes.length?pp.boxes:[pp]):[],province:o.province||((OL().find(l=>l.property_id===o.property_id))||{}).province||'otago',offers:window.OFFERS,labels,
    depositHolder:dh?{holder:dh.holder,other:dh.other_text,by_default:dh.by_default}:null,kiwisaver:((ag.terms||{}).kiwisaver===true)||((o.details||{}).kiwisaver===true),portalUrl:`https://portal.dunnerstunner.co.nz/properties/${o.property_id}/offers/${o.id}`,attached:!big,tooBig:big,again});
  const agency=(DB.agreements||[]).filter(x=>x.property_id===o.property_id&&['signed','countersigned'].includes(x.status)).sort((a,z)=>String(z.created_at).localeCompare(String(a.created_at)))[0];
  sgMail(again?'offer_agreed_copy_again':'offer_agreed_copy','tim',{subject:nt.subject,body:nt.body,agreement_id:agency?agency.id:null,attachments:big?[]:[{name:'Agreement '+p.address+'.pdf',sha256:ag.sha256,path:ag.path}]}); return {attached:!big}; }
async function signInvoke(o){ const b=(o&&o.body)||{}, me=S&&S.user, net='h:'+mockNet(), ua=navigator.userAgent;
  const res=(data,status)=>status&&status>=400?{data:null,error:{message:String(status),context:{json:async()=>data}}}:{data,error:null};
  const calls=JSON.parse(localStorage.getItem('signCalls')||'[]'); calls.push(b.action); localStorage.setItem('signCalls',JSON.stringify(calls));
  if(offline()) return {data:null,error:{message:'Failed to fetch'}};
  const fail=e=>{ save(); return res({ok:false,error:e.message},400); };
  if(b.action==='send_mail'||b.action==='lock'||b.action==='agree'||b.action==='agreed_notice'){ if(!me||!AGENTS.includes(me.email)) return res({error:'Only Tim can do this'},403);
    try{ if(b.action==='lock') return res({ok:true,round:await sgLock(b.signing_id,me.email)});
      if(b.action==='agreed_notice'){ const r_=agreedNoticeMock(b.offer_id,true); save(); return res({ok:true,attached:r_.attached}); }
      if(b.action==='agree'){ if(!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/.test(String(b.accepted_at||''))) return res({error:'Bad request'},400); return res({ok:true,agreement:await sgAgree(b,me)}); }
      // send_mail (mirrors fn/offer_sign_handler.ts and 024): take moves the draft to 'sending' with a pending log row of exactly what
      // goes; a second Send is refused; done records the outcome. localStorage mockMailDoneFail='1': recording fails after the mail went.
      const m=OMD().find(x=>x.id===b.draft_id); if(!m) throw new Error('No such email');
      if(m.status==='sending') throw new Error('This email is already being sent, or may have gone. Check before sending again'); if(m.status!=='draft') throw new Error('This email was already sent or set aside');
      mailCheck(m.offer_id,m.kind,m.signer_id,m.to_addr,m.cc_addr,m.subject,m.body,true); let link=null, tok=null;
      if(['sign_link','reopened'].includes(m.kind)&&holdActive(m.offer_id)) throw new Error('This offer is frozen or withdrawn, so no signing email goes');
      if(m.kind==='sign_link'){ const g=OSG().find(x=>x.id===m.signing_id), sr=OSR().find(x=>x.id===m.signer_id); const w=sgCurrent(g); if(w) throw new Error(w); if(sr.void_at||sr.finished_at||!['ready','signing'].includes(g.status)) throw new Error('Signing is held or finished, so no link is sent');
        tok=offerToken(); Object.assign(sr,{token_hash:shaS(tok),link_sent_at:now(),link_expires_at:new Date(Date.now()+14*864e5).toISOString(),session_hash:null,code_hash:null,code_tries:0}); link=location.origin+location.pathname+'?sign='+tok;
        g.status='signing'; g.sent_at=g.sent_at||now(); sgEv(g,me.email,'sign_links_sent',{signing_id:g.id,signers:1,signer:sr.position,round:g.round_no||1,side:g.side||'purchaser',draft_id:m.id}); }
      const att=m.attach?[{name:m.attach.name,sha256:m.attach.sha256}]:[];
      const L={id:OML().length+1,draft_id:m.id,offer_id:m.offer_id,property_id:m.property_id,kind:m.kind,to_addr:m.to_addr.slice(),cc_addr:(m.cc_addr||[]).slice(),subject:m.subject,body:String(m.body).split('[the signing link]').join(tok?'[personal link]':'[the signing link]'),attachments:att,sent_by:me.email,sent_at:now(),status:'pending',ok:null,error:null,done_at:null};
      OML().push(L); m.status='sending'; save();
      try{ sgMail(m.kind==='sign_link'?'offer_sign_link':m.kind==='reopened'?'offer_change_reopened':'offer_mail_'+m.kind,(m.to_addr||[]).join(', '),{side:(OSG().find(g=>g.id===m.signing_id)||{}).side||null,to_list:m.to_addr,cc:m.cc_addr,subject:m.subject,body:m.body,link,attachments:att,draft_id:m.id}); }
      catch(e){ Object.assign(L,{status:'failed',ok:false,error:String(e.message),done_at:now()}); Object.assign(m,{status:'draft',reviewed_at:null}); save(); return res({ok:false,error:"It didn't send. Nothing has gone. Try again."}); }
      if(localStorage.getItem('mockMailDoneFail')==='1'){ save(); return res({ok:false,maybe_sent:true,error:'This may have gone. Check before sending again.'}); }
      Object.assign(L,{status:'sent',ok:true,done_at:now()}); Object.assign(m,{status:'sent',sent_at:L.sent_at,sent_by:me.email}); OE().push({id:OE().length+1,property_id:m.property_id,offer_id:m.offer_id,at:now(),actor:me.email,kind:'mail_sent',detail:{draft_id:m.id,log_id:L.id,kind:m.kind,to:(m.to_addr||[]).length,cc:(m.cc_addr||[]).length}}); save(); return res({ok:true}); }
    catch(e){ return fail(e); } }
  const tok=String(b.token||''); if(!TOKEN_RE.test(tok)) return res({ok:false});
  const s=OSR().find(x=>x.token_hash&&x.token_hash===shaS(tok)&&x.link_expires_at>now());
  if(!s){ if(b.action==='open'&&hits('bad',net,null,36e5)<30){ OH().push({at:now(),kind:'bad',net}); save(); } return res({ok:false}); }
  const g=OSG().find(x=>x.id===s.signing_id), p=PT().find(x=>x.id===g.property_id);
  const mayAct=()=>!s.finished_at&&!s.void_at&&['signing','held'].includes(g.status), codeOk=()=>mayAct()&&!sgStopFor(s,g);   // 023/024: no code once stopped, frozen, replaced, or while their own request is with Tim
  const me_=()=>{ if(!mayAct()) throw new Error("This link isn't working. Ask Tim for a new one."); if(!/^[A-Za-z0-9_-]{40,64}$/.test(b.session||'')||s.session_hash!==shaS(b.session)||s.session_expires_at<now()) throw new Error('Please enter the code from your email again'); return s; };
  try{
    if(b.action==='open'){ if(!s.opened_at){ s.opened_at=now(); save(); } const e=s.email||''; return res({ok:true,first:s.name.split(' ')[0],address:p.address,finished:!!s.finished_at,stopped:sgStopFor(s,g),held:g.status==='held',side:g.side||'purchaser',round:g.round_no||1,email_hint:e.indexOf('@')>0?e[0]+'***@'+e.split('@')[1]:''}); }
    if(b.action==='send_code'){ if(hits('sign_code',net,null,36e5)>=20) return res({ok:false,reason:'busy'}); OH().push({at:now(),kind:'sign_code',net}); if(!codeOk()||!s.email){ save(); return res({ok:false,reason:'stopped'}); } const inWin=s.codes_window_at&&Date.parse(s.codes_window_at)>Date.now()-36e5; if(inWin&&s.codes_sent>=5) return res({ok:false,reason:'busy'});
      const code=String(Math.floor(Math.random()*1e6)).padStart(6,'0'); Object.assign(s,{code_hash:shaS('mocksalt:'+s.id+':'+code),code_expires_at:new Date(Date.now()+9e5).toISOString(),code_tries:0,codes_sent:inWin?s.codes_sent+1:1,codes_window_at:inWin?s.codes_window_at:now()});
      try{ sgMail('offer_sign_code',s.email,{code,subject:'Your signing code',body:'Your signing code is '+code+'\n\nFrom Tim McGuire, McGuire Real Estate.'}); }catch(_){ save(); return res({ok:false,reason:'mail'}); } save(); return res({ok:true}); }
    if(b.action==='verify'){ if(hits('sign_try',net,null,36e5)>=30) return res({ok:false,reason:'busy'}); OH().push({at:now(),kind:'sign_try',net}); if(!codeOk()){ save(); return res({ok:false,reason:'stopped'}); } if(!s.code_hash){ save(); return res({ok:false,reason:'no_code'}); } if(s.code_expires_at<now()) return res({ok:false,reason:'expired'}); const c=String(b.code||'').replace(/\s+/g,'');
      if(!/^[0-9]{6}$/.test(c)||s.code_hash!==shaS('mocksalt:'+s.id+':'+c)){ s.code_tries++; const t=s.code_tries>=5; if(t) s.code_hash=null; save(); return res({ok:false,reason:t?'tries':'wrong'}); }
      const ses=offerToken(); Object.assign(s,{code_hash:null,code_expires_at:null,code_tries:0,session_hash:shaS(ses),session_expires_at:new Date(Date.now()+72e5).toISOString(),verified_at:now(),user_agent:ua.slice(0,400),net_hash:net}); sgEv(g,s.name,'sign_code_ok',{signing_id:g.id,signer:s.position}); save(); return res({ok:true,session:ses}); }
    me_();
    if(b.action==='state'){ const d=DB.offer_drafts.find(x=>x.id===g.draft_id), bl=(window.__repoBlobs||{})[d.path];
      const ink=sgInk(s), mineT=liveTaps().filter(t=>t.signer_id===s.id).map(t=>({what:'tap',place_id:t.place_id,kind:null,page:null,at:t.at,ref:String(t.id).padStart(20,'0')})), mineM=liveMarks().filter(m=>m.signer_id===s.id).map(m=>({what:'change',place_id:null,kind:m.kind,page:m.page,at:m.at,ref:m.id}));
      const last=mineT.concat(mineM).sort((a,z)=>a.at<z.at?1:a.at>z.at?-1:(a.ref<z.ref?1:-1))[0]||null; if(last) delete last.ref;
      return res({ok:true,signer:{position:s.position,name:s.name,consent_at:s.consent_at,has_marks:!!ink.sig_png,sig_png:ink.sig_png,init_png:ink.init_png,finished_at:s.finished_at,void:!!s.void_at,receipts:OSC().filter(r=>r.signer_id===s.id).map(r=>({guide:r.guide,version:r.version,at:r.at})),last,ever_tapped:OST().some(t=>t.signer_id===s.id)},
        signing:{status:g.status,stopped:sgStopFor(s,g),pages:g.pages,cca_pages:g.cca_pages,draft_sha256:d.sha256,address:p.address,draft_url:bl&&s.consent_at?URL.createObjectURL(bl):null,
          places:g.places.filter(x=>x.signer===s.position).concat(liveReviews().filter(r=>r.signing_id===g.id).flatMap(r=>r.places.filter(x=>x.signer===s.position))),
          round:g.round_no||1,side:g.side||'purchaser',link_changes:!!g.link_changes,terms:{last:(d.edits||{}).term_last??null,retired:(d.edits||{}).retired_numbers||[],style:((d.placed||[]).find(x=>x.id==='further_terms')||{}).number_style||((d.edits||{}).term_last!=null?'dot0':null)},signers:OSR().filter(x=>x.signing_id===g.id&&!x.void_at).length,parties:g.side==='vendor'?offerParties(PO().find(x=>x.id===g.offer_id)):null,
          layers:(g.round_no||1)>1&&s.consent_at?docLayers(g.document_id,g.round_no-1):[],marks:sgMarksOf(g.id).map(m=>Object.assign(m,{mine:(OSM().find(k=>k.id===m.id)||{}).signer_id===s.id})),side_places:(g.round_no||1)>1?sgAllPlaces(g):[],
          revert:revertOffered(g)?{round:(g.round_no||1)-1}:null},taps:liveTaps().filter(t=>t.signer_id===s.id).sort((a,z)=>a.id-z.id).map(t=>t.place_id)}); }
    if(b.action==='undo'){ const r=sgUndo(s,b.scope==='turn'?'turn':b.scope==='last'?'last':b.scope,b.clear===true,s.name); save(); return res(Object.assign({ok:true},r)); }
    if(b.action==='consent'){ sgConsent(s,ua,net); save(); return res({ok:true}); }
    if(b.action==='receipt'){ sgReceipt(s,b.guide,b.version,b.file,b.sha256==null?null:b.sha256,b.pages); save(); return res({ok:true}); }
    if(b.action==='marks'){ sgMarks(s,b.sig,b.init); save(); return res({ok:true}); }
    if(b.action==='tap'){ const r=sgTap(s,b.place); save(); return res(Object.assign({ok:true},r)); }
    if(b.action==='change'){ if(!/^[0-9a-f-]{36}$/i.test(String(b.id||''))||!Number.isInteger(b.page)||!b.geometry||typeof b.geometry!=='object'||!Array.isArray(b.places)) return res({ok:false,error:"That change didn't save. Please try again."},400);
      if(g.link_changes!==true) throw new Error("Tim hasn't switched on changes from this link for this round. You can accept it, decline it, or use Ask Tim for a change");
      if(hits('sign_change',net,null,36e5)>=60) throw new Error('A lot of changes have been made from here in the last hour. Please call Tim on 027 562 7207'); OH().push({at:now(),kind:'sign_change',net});
      const r=sgChange(s,{p_id:b.id,p_kind:b.kind,p_page:b.page,p_geometry:b.geometry,p_target:b.target||null,p_places:b.places}); save();
      // 024: a draft for each reopened link signer, which Tim sends himself; no email to anyone now, Tim included (he hears once per round)
      if(r.reopened>0) (r.reopened_signers||[]).forEach(x=>{ if(!x.email||!x.id) return; try{ const w=window.MAIL.reopenedDraft({first:String(x.name||'').split(' ')[0],address:r.address,by:r.by,side:g.side}); mailInsert('system',{p_offer:g.offer_id,p_kind:'reopened',p_signer:x.id,p_to:[x.email],p_cc:[],p_subject:w.subject,p_body:w.body}); }catch(_){} }); save();
      return res({ok:true,id:r.id,reopened:r.reopened}); }
    // 029: added text or the signer's own initials, name or signature from their link; in Round 1 it holds the round and Tim alone is told
    if(b.action==='mark'){ if(!['note','strike','cross','reinstate','insert',...OWN_K].includes(String(b.kind))||(b.target!=null&&!/^[0-9a-f-]{36}$/i.test(String(b.target)))||!Number.isInteger(b.page)||!b.geometry||typeof b.geometry!=='object'||Array.isArray(b.geometry)) return res({ok:false,error:"That didn't save. Please try again."},400);
      const r=sgDoMark(s,b.kind,b.page,b.geometry,net,true,b.target||null); save(); let emailed=null;
      if(r.held){ emailed=true; try{ sgMail('offer_sign_marked','tim',{mark_kind:b.kind,page:b.page,subject:'A purchaser marked the offer: '+p.address,text:b.kind==='insert'?b.geometry.text:null}); }catch(_){ emailed=false; } }
      save(); return res({ok:true,id:r.id,held:r.held,emailed}); }
    if(b.action==='ask'){ if(s.void_at||['locked','replaced'].includes(g.status)) throw new Error('This version is no longer being signed'); if(holdActive(g.offer_id)) throw new Error(NEUTRAL_STOP); if(ORQ().some(r=>r.signer_id===s.id&&!r.handled_at)) throw new Error(ASKED_STOP); const t=String(b.text||'').trim(); if(t.length<3||t.length>1000) throw new Error('Please say what you would like changed (up to 1,000 characters)');
      OSA().push({id:OSA().length+1,signing_id:g.id,signer_id:s.id,text:t,at:now()}); sgEv(g,s.name,'sign_change_asked',{signing_id:g.id,signer:s.position,length:t.length,round:g.round_no||1,side:g.side||'purchaser'}); let emailed=true;
      const v=g.side==='vendor', later=(g.round_no||1)>1, decline=b.decline===true&&later, who=v?'vendor':later?'purchaser':'buyer';   // worded by side; a decline has its own subject
      try{ sgMail(decline?'offer_sign_decline':'offer_sign_ask','tim',{text:t,side:g.side||'purchaser',subject:decline?(v?'The vendors have declined the offer':"The purchasers have declined the vendors' counteroffer")+' for '+p.address:`A ${who} asks for a change: `+p.address}); }catch(_){ emailed=false; } save(); return res({ok:true,emailed}); }
    // 024 offer_sign_request: a party asks Tim to stop or withdraw; one urgent email to Tim at once; only this signer stops until he acts
    if(b.action==='request'){ const L={finance_changed:'Our financial situation has changed',contract_elsewhere:'We have entered a contract elsewhere',incapacitated:'One of our party is incapacitated',property_integrity:'We have concerns about the integrity of the property',property_viability:'We have concerns about the viability of the property',material_change:'Something important changed while signing was paused'};
      if(s.void_at||!['ready','signing','held','complete'].includes(g.status)||sgCurrent(g)) throw new Error(NEUTRAL_STOP); if(ORQ().some(x=>x.signer_id===s.id&&!x.handled_at)) throw new Error(ASKED_STOP); const kind=b.kind; if(!['freeze','withdraw','revert'].includes(kind)) throw new Error('Choose stop for now, or withdraw');
      if(kind==='revert'&&!revertOffered(g)) throw new Error('Going back is offered only after signing was paused on this round. Use Ask Tim for a change instead');
      if(!(b.reason_key in L)&&b.reason_key!=='other') throw new Error('Choose a reason'); const why=b.reason_key==='other'?String(b.reason||'').trim():L[b.reason_key]; if(why.length<3||why.length>500) throw new Error('Type the reason (3 to 500 characters)');
      if(ORQ().some(x=>x.signer_id===s.id&&!x.handled_at)||ORQ().filter(x=>x.signer_id===s.id&&Date.parse(x.at)>Date.now()-36e5).length>=5) throw new Error(ASKED_STOP);   // one open request at a time
      const rq={id:uid(),offer_id:g.offer_id,property_id:g.property_id,signing_id:g.id,signer_id:s.id,side:g.side||'purchaser',kind,reason_key:b.reason_key,reason:why,at:now(),net_hash:net,handled_at:null,handled_by:null,handled_as:null}; ORQ().push(rq);
      sgEv(g,s.name,'party_request',{request_id:rq.id,kind,side:rq.side,signer:s.position,round:g.round_no||1,reason_key:b.reason_key,reason:why}); let emailed=true; const v=rq.side==='vendor';
      try{ sgMail('offer_sign_request','tim',{side:rq.side,request:kind,reason:why,subject:window.MAIL.requestNotice({kind,side:rq.side,round:g.round_no||1,name:s.name,address:p.address,reason:why,portalUrl:''}).subject}); }catch(_){ emailed=false; } save(); return res({ok:true,emailed}); }
    if(b.action==='finish'){ const r=sgFinish(s,ua,net,null,null); save(); if(!r.complete) return res({ok:true,complete:false}); try{ const rd=await sgLock(r.signing_id,'system (last signer finished)'); return res({ok:true,complete:true,locked:true,round:rd.round}); }catch(_){ return res({ok:true,complete:true,locked:false}); } }
  }catch(e){ return fail(e); }
  return res({error:'Bad request'},400); }
// 036: the private video bucket (MP4, WebM, MOV, 50 MB), Tim only, under appraisals/<id>/header/ or /intro/, nothing added or
// removed once the appraisal is sent. localStorage mockVideoLimit = bytes: the project's global upload limit (the Free plan's 50 MB).
function videoBucket(){ return {
  upload:(p,blob,o)=>{ logCall('up:'+AVB+':'+p); if(offline()) return netFail(); if(!isAgentMe()) return bad('new row violates row-level security policy');
    const f=String(p).split('/'); if(f[0]!=='appraisals'||!['header','intro'].includes(f[2])||f.length<4||!(DB.appraisal_views||[]).some(v=>v.id===f[1]&&v.status!=='sent')) return bad('new row violates row-level security policy');
    if(SO()[p]) return Promise.resolve({data:null,error:{message:'The resource already exists',statusCode:'409'}});
    const mime=(o&&o.contentType)||blob.type; if(!AV_MIME.includes(mime)) return bad('mime type '+mime+' is not supported');
    const lim=Math.min(52428800,+localStorage.getItem('mockVideoLimit')||52428800); if(blob.size>lim) return bad('The object exceeded the maximum allowed size');
    SO()[p]={size:blob.size,mime,bucket:AVB}; (window.__repoBlobs||={})[p]=blob; save(); return ok({path:p}); },
  createSignedUrl:p=>{ if(offline()) return netFail(); if(!isAgentMe()||!SO()[p]||SO()[p].bucket!==AVB) return bad('Object not found'); const bl=(window.__repoBlobs||{})[p]; return ok({signedUrl:bl?URL.createObjectURL(bl):'data:video/webm;base64,'}); },
  remove:(ps)=>{ if(offline()) return netFail(); if(!isAgentMe()) return ok([]); const gone=(ps||[]).filter(p=>{ const f=String(p).split('/'); return SO()[p]&&SO()[p].bucket===AVB&&!avSent(f[1]); }); gone.forEach(p=>{ delete SO()[p]; }); save(); return ok(gone.map(name=>({name}))); },
  copy:(from,to)=>apCopy(AVB,from,to) }; }
// ── migration 035 and phase C2's functions (mirrors fn/appraisal_fetch_handler.ts and fn/appraisal_ai_handler.ts; no network, no model) ──
// appraisal-fetch: localStorage fetchMode = 'blocked' | 'none' | 'offline' changes the answer; fetchCount = how many photos a page gives
// (default 4). Staged photos go into storage under fetch-<SHA-256 of the image link>, as the function names them; keep files them.
// doc-prefill appraisal_report: reportMode = 'off' | 'fail'; reportResult = the reading (as fn/prefill_shared.ts readReportResult
// gives it). buyer_check: buyerMode = 'off' | 'fail'; buyerResult = { subject: {verdict, reason}, byAddress: { address: {verdict, reason} } }.
// Every call is in localStorage c2Calls; every model call is an ai_calls row with the appraisal's id.
const c2Log=b=>{ try{ const l=JSON.parse(localStorage.getItem('c2Calls')||'[]'); l.push(b); localStorage.setItem('c2Calls',JSON.stringify(l)); }catch(_){} };
const fnErr=(status,body)=>Promise.resolve({data:null,error:{message:String(status),context:{json:async()=>body}}});
const FETCHED=/^appraisals\/([0-9a-zA-Z-]+)\/comps\/([0-9a-zA-Z-]+)\/fetch-([0-9a-f]{32})\.(jpg|png|webp)$/;
function fetchInvoke(o){ const b=(o&&o.body)||{}, m=localStorage.getItem('fetchMode'); c2Log(Object.assign({fn:'appraisal-fetch'},b));
  if(offline()||m==='offline') return Promise.resolve({data:null,error:{message:'Failed to fetch'}});
  if(!isAgentMe()) return fnErr(403,{error:'Only Tim can do this'});
  const c=(DB.appraisal_comps||[]).find(x=>x.id===b.comp_id&&x.appraisal_id===b.appraisal_id); if(!c) return fnErr(404,{ok:false,error:"That comparable isn't on this appraisal."}); if(avSent(c.appraisal_id)) return fnErr(409,{ok:false,error:SENT_MSG});
  const h=u=>window.SIGN.sha256Hex(u).slice(0,32);
  if(b.action==='fetch'){
    if(m==='blocked') return ok({ok:false,reason:'blocked',message:"That site wouldn't let the photos be fetched (it turns away automatic downloads). Save them from the listing into your download folder, then drop them in under Photos from your download folder."});
    if(m==='none') return ok({ok:false,reason:'no_photos',message:'No listing photos were found on that page. If the site loads them as you scroll, save them into your download folder instead.'});
    const urls=b.page_url?Array.from({length:+localStorage.getItem('fetchCount')||4},(_,i)=>'https://photos.example.com/rb/'+h(b.page_url).slice(0,6)+'-'+(i+1)+'.jpg'):(b.image_urls||[]).slice(0,20);
    const photos=urls.map(u=>{ const path='appraisals/'+b.appraisal_id+'/comps/'+b.comp_id+'/fetch-'+h(u)+'.jpg'; SO()[path]={size:5000,mime:'image/jpeg',bucket:AMB}; return {path,image_url:u,mime:'image/jpeg',size:5000,url:PNG1}; });
    save(); return ok({ok:true,page_url:b.page_url||null,photos,skipped:b.page_url?[{image_url:'https://photos.example.com/rb/logo.svg',why:'Not a JPEG, PNG or WebP photo.'}]:[]}); }
  if(b.action==='keep'){ const have=(DB.appraisal_media||[]).filter(x=>x.comp_id===c.id); let pos=have.reduce((n,x)=>Math.max(n,x.position||0),0); const rows=[];
    for(const k of (b.keep||[])){ const mm=FETCHED.exec(String(k.path||'')); if(!mm||mm[1]!==b.appraisal_id||mm[2]!==b.comp_id||h(String(k.image_url||''))!==mm[3]) return fnErr(400,{ok:false,error:"A photo didn't match the link it came from, so nothing was filed. Fetch the photos again."});
      if(have.some(x=>x.path===k.path)) continue; const so=SO()[k.path]; if(!so) return fnErr(409,{ok:false,error:"The photos weren't filed: The photo isn't in storage yet. Try again"});
      rows.push({id:uid(),appraisal_id:b.appraisal_id,comp_id:b.comp_id,path:k.path,file_name:String(k.image_url).split('/').pop(),mime_type:so.mime,size_bytes:so.size,position:++pos,cover:false,source:'url',source_url:/^https:\/\//.test(k.image_url)?k.image_url:null,page_url:b.page_url||null,created_by:S.user.email,created_at:now()}); }
    (DB.appraisal_media||=[]).push(...rows); const gone=(b.discard||[]).filter(p=>{ const mm=FETCHED.exec(String(p)); return mm&&mm[1]===b.appraisal_id&&mm[2]===b.comp_id&&!have.some(x=>x.path===p)&&!rows.some(r=>r.path===p)&&SO()[p]; }); gone.forEach(p=>{ delete SO()[p]; });
    save(); return ok({ok:true,kept:rows.length,removed:gone.length}); }
  return fnErr(400,{error:'Bad request'}); }
// ── migration 038: Tim's About and contact (site_profile, one row, read by anyone through site_profile_public), the public images
// bucket (site-public: anyone reads, Tim writes under profile/ or about/), and "Send a message" (contact_send: signed in, bounded,
// five a day each; Tim reads contact_messages and marks them done). Mirrors migrations/038_site_profile_contact.sql. localStorage
// contactMails: every email notify would send for a message (always to Tim, once each).
const SITE_CH=['call','text','email','form','whatsapp','messenger','discord','telegram','signal'];
const SITE_VAL={whatsapp:/^\+?[0-9 ]{8,20}$/,signal:/^\+?[0-9 ]{8,20}$/,messenger:/^[A-Za-z0-9.]{3,50}$/,telegram:/^[A-Za-z][A-Za-z0-9_]{4,31}$/,discord:/^[A-Za-z0-9-]{2,32}$/};
function siteRow(){ DB.site_profile||=[]; if(!DB.site_profile.length) DB.site_profile.push({id:true,name:'Tim McGuire',licence:'',phone:'027 562 7207',email:'tim@mcguire.co.nz',photo_path:null,about:{},
  channels:[{key:'call',on:true},{key:'text',on:true},{key:'email',on:true},{key:'form',on:true}].concat(['whatsapp','messenger','discord','telegram','signal'].map(k=>({key:k,on:false,value:''}))),updated_at:now()}); return DB.site_profile[0]; }
function siteTable(table,op,single){ if(offline()) throw new Error('Failed to fetch');
  if(op!=='select') throw new Error('permission denied for table '+table);
  if(!isAgentMe()) return {data:single?null:[],error:null};
  if(table==='site_profile') siteRow(); return null; }
// site_profile_public(): what anyone may read (also what 037 seals into a sent appraisal, as it is at that moment)
function sitePublic(r){ const chans=(r.channels||[]).filter(c=>c.on&&(c.key==='call'||c.key==='text'?!!r.phone:c.key==='email'?!!r.email:c.key==='form'?true:!!c.value&&SITE_VAL[c.key]&&SITE_VAL[c.key].test(c.value))).map(c=>({key:c.key,value:c.value||''}));
  const onK=k=>(r.channels||[]).some(c=>c.key===k&&c.on);   // off means off: no phone unless Call or Text is on, no email unless Email is on
  return JSON.parse(JSON.stringify({name:r.name,licence:r.licence,phone:onK('call')||onK('text')?r.phone:'',email:onK('email')?r.email:'',photo_path:r.photo_path,about:r.about||{},channels:chans})); }
function siteRpc(name,a,me){ if(offline()) return netFail();
  const r=siteRow(), c=v=>JSON.parse(JSON.stringify(v));
  if(name==='site_profile_public') return ok(sitePublic(r));
  if(name==='agent_site_profile_save'){ if(!isAgentMe()) return bad('Agent only'); const p=a.p||{};
    if(p.email&&!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(p.email)) return bad('That email address does not look right'); if(p.phone&&!/^\+?[0-9 ()-]{6,30}$/.test(p.phone)) return bad('That phone number does not look right');
    const seen=[]; for(const c of (p.channels||[])){ if(!SITE_CH.includes(c.key)) return bad('Not a way to reach you: '+c.key); if(seen.includes(c.key)) return bad('Each way to reach you once'); seen.push(c.key); if(SITE_VAL[c.key]&&c.value&&!SITE_VAL[c.key].test(String(c.value).trim())) return bad('That '+c.key+' detail does not look right'); }
    if(p.photo_path&&!/^profile\/[A-Za-z0-9._-]{1,80}$/.test(p.photo_path)) return bad('That picture is not in its folder');
    const about={}; for(const k of ['tim','agency']){ const t=(p.about||{})[k]||{}; if(t.image_path&&!/^about\/[A-Za-z0-9._-]{1,80}$/.test(t.image_path)) return bad('That About image is not in its folder'); about[k]={heading:String(t.heading||'').trim().slice(0,120),body:String(t.body||'').trim().slice(0,6000),image_path:t.image_path||null}; }
    Object.assign(r,{name:String(p.name||'').trim().slice(0,80),licence:String(p.licence||'').trim().slice(0,160),phone:String(p.phone||'').trim(),email:String(p.email||'').trim(),photo_path:p.photo_path||null,about,channels:(p.channels||[]).map(c=>({key:c.key,on:!!c.on,value:String(c.value||'').trim()})),updated_at:now()});
    try{ const l=JSON.parse(localStorage.getItem('mockSiteCalls')||'[]'); l.push(c(p)); localStorage.setItem('mockSiteCalls',JSON.stringify(l)); }catch(_){}
    save(); return ok(c(r)); }
  if(name==='contact_send'){ if(!(me&&me.email)) return bad('Sign in to send a message'); const em=me.email.toLowerCase();
    const nm=String(a.p_name||'').trim(), msg=String(a.p_message||'').trim(); if(!nm||nm.length>80) return bad('Add your name (up to 80 letters)'); if(!msg||msg.length>1000) return bad('Write your message (up to 1,000 letters)');
    if(a.p_phone&&!/^\+?[0-9 ()-]{6,30}$/.test(a.p_phone)) return bad('That phone number does not look right'); if(!['call','text','email'].includes(a.p_preferred||'email')) return bad('Choose how Tim should reply');
    const day=Date.now()-864e5; if((DB.contact_messages||[]).filter(m=>m.from_email===em&&Date.parse(m.sent_at)>day).length>=5) return bad('You have sent five messages today. Please call or text Tim instead');
    const row={id:uid(),from_email:em,name:nm,phone:String(a.p_phone||'').trim(),preferred:a.p_preferred||'email',message:msg,appraisal_id:(DB.appraisal_views||[]).some(v=>v.id===a.p_appraisal)?a.p_appraisal:null,page:String(a.p_page||'').slice(0,200),sent_at:now(),emailed_at:null,done_at:null,done_by:null};
    (DB.contact_messages||=[]).push(row); save(); return ok(row.id); }
  if(name==='agent_contact_done'){ if(!isAgentMe()) return bad('Agent only'); const m=(DB.contact_messages||[]).find(x=>x.id===a.p_id); if(m&&!m.done_at){ m.done_at=now(); m.done_by=meEmail(); } save(); return ok(null); }
  return bad('Bad request'); }
// notify type 'contact' (fn/notify.ts): signed in, the message's own sender, once per message, to Tim only
function contactNotify(b){ const me=S&&S.user; if(!(me&&me.email)) return fnErr(403,{error:'Not allowed'});
  const m=(DB.contact_messages||[]).find(x=>x.id===b.message_id&&!x.emailed_at&&x.from_email===me.email.toLowerCase()); if(!m) return ok({ok:true,note:'nothing to send'});
  m.emailed_at=now(); const sp=(DB.site_profile||[])[0], se=sp&&sp.email&&/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(sp.email)?sp.email:'';
  const l=JSON.parse(localStorage.getItem('contactMails')||'[]'); l.push({to:se||'tim@mcguire.co.nz',message_id:m.id,subject:'Message from '+m.name}); localStorage.setItem('contactMails',JSON.stringify(l)); save(); return ok({ok:true}); }
// 080 section 4: agent_site_photo, Tim's list of Dunedin photos on the site_profile row, and the sales report's one picture in the public
// bucket (SHARE_P: added, then replaced; its real address, which a test serves from localStorage mockBlobs). mockShareFail: a save refused
// with these words. mockShareOpts: how the last one was sent.
const SHARE_P='share/sales-report.jpg';
function sitePhotoRpc(a){ if(offline()) return netFail(); if(!isAgentMe()) return bad('Agent only'); const op=a.p_op, it=a.p_item||{}, k=it.key||null, r=siteRow(); let l=r.site_photos=JSON.parse(JSON.stringify(r.site_photos||[]));   // its own list: a page holding the one it read before isn't changed by this

  if(!['add','credit','remove','used'].includes(op)) return bad('Not something a photo can do'); if(k?!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(k):op!=='used') return bad('Which photo?');
  const cr=String(it.credit||'').replace(/\s+/g,' ').replace(/^ *photo *: */i,'').trim(); if(['add','credit'].includes(op)&&(!cr||cr.length>60)) return bad('Say who took the photo, in up to 60 letters');
  const has=l.some(x=>x.key===k), up=(b,p)=>SO()[p]&&SO()[p].bucket===b&&SO()[p].mime==='image/jpeg';
  if(op==='add'){ if(!has){ if(l.length>=60) return bad('Your library holds 60 photos. Remove one first'); if(!['.jpg','.thumb.jpg'].every(x=>up(HLB_M,'photos/'+k+x))) return bad("The photo isn't in storage yet. Try again");
    l.unshift({key:k,credit:cr,name:String(it.name||'').slice(0,200),width:it.width||null,height:it.height||null,added_at:now(),used_at:null}); } }
  else { if(op!=='remove'&&k&&!has) return bad("That photo isn't in your library"); if(op==='used'&&!up(SPB,SHARE_P)) return bad("The picture isn't saved yet. Try again");
    if(op==='remove') l=r.site_photos=l.filter(x=>x.key!==k); else if(op==='credit') l.find(x=>x.key===k).credit=cr; else l.forEach(x=>{ x.used_at=x.key===k?now():null; }); }
  // mockLoseReply = its name (or its name and ':<n>': the next n answers are lost)
  save(); const lo=String(localStorage.getItem('mockLoseReply')||'').split(':'); if(lo[0]==='agent_site_photo'){ if(+lo[1]>1) localStorage.setItem('mockLoseReply',lo[0]+':'+(lo[1]-1)); else localStorage.removeItem('mockLoseReply'); return netFail(); } return ok(JSON.parse(JSON.stringify(l))); }
const SPB='site-public', SP_MIME=['image/jpeg','image/png','image/webp'];
function sitePublicBucket(){ return {
  upload:(p,blob,o)=>{ logCall('up:'+SPB+':'+p); if(offline()) return netFail(); if(!isAgentMe()) return bad('new row violates row-level security policy');
    const f=String(p).split('/'); if(p!==SHARE_P&&(!['profile','about'].includes(f[0])||f.length!==2)) return bad('new row violates row-level security policy');
    if(p===SHARE_P&&SO()[p]&&!(o&&o.upsert)) return Promise.resolve({data:null,error:{message:'The resource already exists',statusCode:'409'}});
    if(p===SHARE_P){ if(localStorage.getItem('mockShareFail')) return bad(localStorage.getItem('mockShareFail')); try{ localStorage.setItem('mockShareOpts',JSON.stringify(o)); }catch(_){} }
    const mime=(o&&o.contentType)||blob.type; if(!SP_MIME.includes(mime)) return bad('mime type '+mime+' is not supported'); if(blob.size>2097152) return bad('The object exceeded the maximum allowed size');
    SO()[p]={size:blob.size,mime,bucket:SPB}; (window.__repoBlobs||={})[p]=blob; save(); return p===SHARE_P?blobKeep(p,blob).then(()=>ok({path:p})):ok({path:p}); },   // the answer comes once the file is really there
  // a public bucket: anyone gets the link (here, the file itself when it is to hand in this page, else a small stand-in picture)
  getPublicUrl:p=>{ if(p===SHARE_P) return {data:{publicUrl:'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/storage/v1/object/public/'+SPB+'/'+p}}; const bl=(window.__repoBlobs||{})[p]; return {data:{publicUrl:bl?URL.createObjectURL(bl):PNG1}}; },
  // like storage: a remove gives back only the files it really removed. Without Tim's read rule (038) it finds no row and gives back
  // nothing, with no error; mockSiteRemoveFail plays that, so the page must check what came back
  remove:(ps)=>{ logCall('rm:'+SPB+':'+(ps||[]).join(',')); if(offline()) return netFail(); if(!isAgentMe()||localStorage.getItem('mockSiteRemoveFail')) return ok([]);
    const gone=[]; (ps||[]).forEach(p=>{ if(SO()[p]&&SO()[p].bucket===SPB){ delete SO()[p]; gone.push({name:p}); } }); save(); return ok(gone); } }; }
// 050: doc-prefill's priorities_prefill (fn/appraisal_ai_handler.ts prioritiesPrefill): Tim only; the inputs exactly as the database's
// appraisal_priorities_inputs gathers them (only each person's own written answers and the ticked What I heard lines), a stand-in for
// Haiku that suggests from them (reason_selling to the first motivation question, price_thoughts to the first price question, a heard
// line about a date to the first time question), saved as appraisal_priorities_suggest_save saves them, one ai_calls row per person.
// localStorage mockPriAi: what was sent to the model, for the tests.
function priPrefillInvoke(o){ const b=(o&&o.body)||{};
  if(offline()) return Promise.resolve({data:null,error:{message:'Failed to fetch'}});
  if(!isAgentMe()) return fnErr(403,{error:'Not allowed'});
  const v=(DB.appraisal_views||[]).find(x=>x.id===b.appraisal_id); if(!v) return fnErr(404,{ok:false,error:'Appraisal not found'});
  const chain=apChain(v.id), sn=APS().filter(x=>x.chain_id===chain).sort((x,y)=>y.version-x.version)[0]||null, Q=window.QA, base=(DB.appraisal_views||[]).find(x=>x.id===chain)||v;
  const ems=sn?sn.recipients.map(r=>String(r.email).toLowerCase()):[...new Set(PP().filter(x=>x.property_id===v.property_id&&['owner','contact'].includes(x.role||'owner')&&x.email).map(x=>x.email.toLowerCase()))];
  const heard=sn?[].concat(...sn.content.sections.filter(x=>x.type==='heard').map(x=>(x.items||[]).filter(i=>typeof i==='string'))):[].concat(...(base.sections||[]).filter(x=>x.type==='heard').map(x=>apLines(x.items)));
  const setOf=Q.priSet(((DB.appraisal_views||[]).find(x=>x.id===(sn?sn.appraisal_id:base.id))||{}).setup?.priorities);
  const QQ=DB.qa_questions||[], sent=[]; let n=0;
  ems.forEach(em=>{ const src=(DB.qa_answers||[]).filter(a=>a.property_id===v.property_id&&a.by_vendor&&['questionnaire','appointment_confirmation','quiet_list_seller_form'].includes(a.source)&&(QQ.find(q=>q.key===a.question_key)||{vendor_visible:true}).vendor_visible!==false
      &&((a.source==='questionnaire'&&(DB.prelistings||[]).some(l=>l.id===a.source_ref&&String(l.contact_email||'').toLowerCase()===em))||(a.source!=='questionnaire'&&String(a.recorded_by||'').toLowerCase()===em)))   // per person, never per shared contact
      .map(a=>({kind:a.source,key:a.question_key,question:(QQ.find(q=>q.key===a.question_key)||{}).text||a.question_key,text:typeof a.value==='string'?a.value:JSON.stringify(a.value)}))
      // 053: what this person answered with Tim in person (their own row, never a shared set)
      .concat((DB.qa_answers||[]).filter(a=>a.source==='appraisal_priorities'&&a.value&&a.value.with_tim===true&&PRI().some(r=>r.id===a.source_ref&&r.chain_id===chain&&r.email===em&&!r.together))
        .map(a=>({kind:'in_person',key:a.question_key,question:a.value.q||a.question_key,text:[a.value.choice,a.value.date,a.value.ticked?'Ticked':'',a.value.text].filter(Boolean).join('. ')})))
      .concat(heard.map(h=>({kind:'heard',question:'What I heard from you',text:h})));
    sent.push({email:em,sources:src}); if(!src.length) return;
    (DB.ai_calls||=[]).push({id:uid(),purpose:'appraisal priorities prefill',model:'claude-haiku-4-5',ok:true,error:null,input_tokens:10,output_tokens:10,files:0,appraisal_id:chain,agent:'agent',created_at:now()});
    const first=c=>setOf.qs.find(q=>q.counts===c&&!q.off), sug={}, put=(q,ans,s0)=>{ if(!q) return; const a=Q.answerOf(q,ans); if(!a) return; delete a.q; delete a.type; sug[q.key]={answer:a,sources:[s0].map(x=>({kind:x.kind,question:x.question,text:x.text.slice(0,500)})),shown:false,at:now()}; };
    src.forEach(x=>{ if(x.key==='reason_selling') put(first('motivation'),{text:x.text},x); if(x.key==='price_thoughts') { const q=first('price'); put(q,{text:x.text},x); } if(x.kind==='heard'&&/\b(by|before)\b/i.test(x.text)) put(first('time'),{text:x.text},x); });
    let r=PRI().find(x=>x.chain_id===chain&&x.email===em); const keep={}; if(r) Object.entries(r.suggestions||{}).forEach(([k,x])=>{ if(x.shown) keep[k]=x; });
    Object.entries(sug).forEach(([k,x])=>{ if(!keep[k]){ keep[k]=x; n++; } });
    if(!r){ r={id:uid(),chain_id:chain,property_id:v.property_id,snapshot_id:sn?sn.id:null,email:em,contact_id:null,qset:setOf,started_at:null,updated_at:now(),finished_at:null,seen_at:null,seen_by:null,corners:{},suggestions:{},suggested_at:null,suggest_model:null}; PRI().push(r); }
    r.suggestions=keep; r.suggested_at=now(); r.suggest_model='claude-haiku-4-5'; });
  localStorage.setItem('mockPriAi',JSON.stringify(sent)); save();
  return ok({ok:true,people:sent.filter(x=>x.sources.length).length,suggested:n}); }
const PRI=()=>(DB.appraisal_priorities||=[]);
function apprAiInvoke(o){ const b=(o&&o.body)||{}; c2Log(Object.assign({fn:'doc-prefill'},b));
  if(offline()) return Promise.resolve({data:null,error:{message:'Failed to fetch'}});
  if(!isAgentMe()) return fnErr(403,{error:'Not allowed'});
  const av=(DB.appraisal_views||[]).find(v=>v.id===b.appraisal_id); if(!av) return fnErr(404,{ok:false,error:'Appraisal not found'}); if(av.status==='sent') return fnErr(409,{ok:false,error:SENT_MSG});
  const log=(purpose,ok_,files)=>(DB.ai_calls||=[]).push({id:(DB.ai_calls.length+1),at:now(),purpose,model:'claude-haiku-5-5',ok:ok_,files,appraisal_id:av.id,agent:S.user.email});
  if(b.mode==='appraisal_report'){ const m=localStorage.getItem('reportMode'), d=(DB.property_documents||[]).find(x=>x.id===b.document_id);
    if(!d) return fnErr(409,{ok:false,error:"That report isn't on the property file"}); if(d.property_id!==av.property_id) return fnErr(409,{ok:false,error:'That report is on another property'});
    if(d.kind!=='Comparables or market report'||d.mime_type!=='application/pdf') return fnErr(409,{ok:false,error:'Only a PDF added as a comparables or market report can be read here'});
    if(m==='off') return ok({ok:false,reason:'off',message:"Reading reports isn't switched on yet. Your report is saved on the property file."});
    if(m==='fail'){ log('appraisal report read',false,1); save(); return ok({ok:false,reason:'failed',message:"The AI didn't give a usable answer. Try again. Your report is saved, so you can read it again."}); }
    const result=JSON.parse(localStorage.getItem('reportResult')||'{"report":{"source":"other"},"comps":[],"market":[]}'); log('appraisal report read',true,1);
    const r={id:uid(),appraisal_id:av.id,document_id:d.id,result,model:'claude-haiku-5-5',pages:6,read_by:S.user.email,read_at:now(),imported:null,imported_by:null,imported_at:null}; (DB.appraisal_reports||=[]).push(r); save();
    return ok({ok:true,report_id:r.id,result,pages:6}); }
  if(b.mode==='buyer_check'){ const m=localStorage.getItem('buyerMode'), low=s=>String(s||'').trim().toLowerCase();
    const cbc=new Set(); (DB.suburb_groups||[]).filter(g=>g.mode==='case_by_case').forEach(g=>(g.suburbs||[]).forEach(s=>cbc.add(low(s))));
    const sales=(DB.appraisal_comps||[]).filter(c=>c.appraisal_id===av.id&&c.shown!==false&&cbc.has(low(c.suburb)));
    if(!sales.length) return ok({ok:true,checked:0,message:'None of the comparables on show are in a suburb you check case by case.'});
    if(m==='off') return ok({ok:false,reason:'off',message:"The AI check isn't switched on yet, so nothing is flagged."});
    if(m==='fail'){ log('appraisal buyer check',false,0); save(); return ok({ok:false,reason:'failed',message:"The AI check didn't work this time, so nothing is flagged. Check those sales yourself, or try again."}); }
    const R=JSON.parse(localStorage.getItem('buyerResult')||'{}'), comps={}; sales.forEach(c=>{ comps[c.id]=(R.byAddress||{})[c.address]||{verdict:'unclear',reason:''}; });
    const subject=R.subject||{verdict:'unclear',reason:''}; log('appraisal buyer check',true,0);
    const row={id:uid(),appraisal_id:av.id,subject,comps,model:'claude-haiku-5-5',checked_by:S.user.email,checked_at:now()}; (DB.appraisal_buyer_checks||=[]).push(row); save();
    return ok({ok:true,check_id:row.id,checked:sales.length,subject,comps}); }
  // 036 appraisal_draft (mirrors fn/appraisal_ai_handler.ts draftPart): Sonnet drafts one part from what is on file, never the client
  // heart. draftMode = 'off' | 'fail'; draftResult_<part> = the cleaned result (as fn/prefill_shared.ts readDraftResult gives it).
  // What would have been sent (question and fact keys) is kept in the appraisal_drafts row's inputs, as the function saves it.
  if(b.mode==='appraisal_draft'){ const m=localStorage.getItem('draftMode'), part=b.part;
    if(!['ad','heard','buyers','compare'].includes(part)) return fnErr(400,{error:'Bad request'});
    if(!(av.setup&&av.setup.v)) return fnErr(409,{ok:false,error:'This appraisal was loaded by hand, so it has no sections to draft'});
    // 038 compare: one comparable on this appraisal against their home (draftResult_compare = { text, private_note, problems })
    if(part==='compare'){ const cp=(DB.appraisal_comps||[]).find(x=>x.id===b.comp_id&&x.appraisal_id===av.id); if(!cp) return fnErr(404,{ok:false,error:"That comparable isn't on this appraisal."});
      if(m==='off') return ok({ok:false,reason:'off',message:"Drafting isn't switched on yet. Write it yourself for now."});
      const logS=(ok_)=>(DB.ai_calls||=[]).push({id:(DB.ai_calls.length+1),at:now(),purpose:'appraisal compare draft',model:'claude-sonnet-5-5',ok:ok_,files:0,appraisal_id:av.id,agent:S.user.email});
      if(m==='fail'){ logS(false); save(); return ok({ok:false,reason:'failed',message:"The AI didn't give a usable draft this time. Try again, or write it yourself."}); }
      const R=JSON.parse(localStorage.getItem('draftResult_compare')||'null')||{text:'This home ('+cp.address+') has '+(cp.bedrooms||'some')+' bedrooms; yours has the bigger section.',private_note:'',problems:[]}; logS(true);
      // 066: what the draft read of the scale and chips, as the function records it (counts and a flag, never the chips' words)
      const sold_=cp.status==='sold'||cp.status==='context', NN=window.APPR&&window.APPR.NEVER_NAMED, LIFT=(window.PLISTS&&window.PLISTS.COMP_LIFTED)||[], lif=(cp.compare_lifted||[]).filter(x=>LIFT.includes(x)||!(NN&&NN.test(x))).length;
      const HK=x=>(window.APPR&&window.APPR.heldKind?window.APPR.heldKind(x):''), hl=sold_?(cp.compare_held||[]).filter(x=>!HK(x)).length:0, hw=sold_&&(cp.compare_held||[]).some(x=>HK(x)==='work');
      const inp={comp:cp.id,questions:[],facts:[],visit_notes:false}; if(Number.isInteger(cp.compare_step)){ inp.scale=true; inp.step=cp.compare_step; } if(lif) inp.lifted=Math.min(12,lif); if(hl) inp.held=Math.min(12,hl); if(hw) inp.held_work=true;
      const row={id:uid(),appraisal_id:av.id,part,result:R,inputs:inp,model:'claude-sonnet-5-5',made_by:S.user.email,made_at:now()}; (DB.appraisal_drafts||=[]).push(row); save();
      return ok({ok:true,draft_id:row.id,part,result:R}); }
    const IB=k=>/^ib_/.test(k)||k==='ideal_for'||/^story_/.test(k), NEVER=['client_heart','tim_price_fit','tim_motivation_fit','tim_time_fit'];
    const ans=(DB.qa_answers||[]).filter(x=>x.property_id===av.property_id&&!NEVER.includes(x.question_key));
    const qs=Array.from(new Set(ans.filter(x=>part==='heard'?!IB(x.question_key)||/^story_/.test(x.question_key):IB(x.question_key)).map(x=>x.question_key)));
    const notes=part==='heard'&&(DB.first_visits||[]).some(v=>v.property_id===av.property_id&&String(v.notes||'').trim());
    const facts=part==='ad'?(b.facts||[]).filter(k=>window.APPR.HOME_FACT_KEYS.includes(k)):[];
    if(!qs.length&&!notes&&!facts.length) return ok({ok:false,reason:'nothing',message:part==='heard'?"There's nothing to draft from yet: no answers from Questions before we meet or the first visit.":part==='buyers'?"There's nothing to draft from yet: their story and the ideal buyers are noted on the first visit.":"Tick some key details first, so the advertisement has facts to work from."});
    if(m==='off') return ok({ok:false,reason:'off',message:"Drafting isn't switched on yet. Write it yourself for now."});
    const purpose='appraisal '+part+' draft'; const logS=(ok_)=>(DB.ai_calls||=[]).push({id:(DB.ai_calls.length+1),at:now(),purpose,model:'claude-sonnet-5-5',ok:ok_,files:0,appraisal_id:av.id,agent:S.user.email});
    if(m==='fail'){ logS(false); save(); return ok({ok:false,reason:'failed',message:"The AI didn't give a usable draft this time. Try again, or write it yourself."}); }
    const result=JSON.parse(localStorage.getItem('draftResult_'+part)||'{}'); logS(true);
    const row={id:uid(),appraisal_id:av.id,part,result,inputs:{questions:qs,facts,visit_notes:!!notes},model:'claude-sonnet-5-5',made_by:S.user.email,made_at:now()}; (DB.appraisal_drafts||=[]).push(row); save();
    return ok({ok:true,draft_id:row.id,part,result}); }
  return fnErr(400,{error:'Bad request'}); }
window.supabase={createClient(){ return {
  // the real client's rpc gives a builder with .then only (no .catch or .finally), so the page must await it inside try; a mock that
  // handed back a full Promise let `rpc(...).catch(...)` pass here while it threw on the live portal (the chip Add button, 17 Dec 2026)
  // 072 (review): with mockRpcLog '1', each call's name is kept in mockRpcCalls, so a test can count the calls one tap makes
  from:q, rpc:(n,a)=>{ try{ if(localStorage.getItem('mockRpcLog')==='1'){ const l=JSON.parse(localStorage.getItem('mockRpcCalls')||'[]'); l.push(n); localStorage.setItem('mockRpcCalls',JSON.stringify(l)); } }catch(_){}
    const p=rpc(n,a);
    // window.__flight[name]: how many calls of each function are unanswered now, and the most there have been at once on this page
    const fl=(window.__flight||={}), c=(fl[n]||={now:0,max:0}); c.now++; c.max=Math.max(c.max,c.now); const done=()=>{ c.now--; }; Promise.resolve(p).then(done,done);
    return {then:(f,r)=>Promise.resolve(p).then(f,r)}; }, functions:{invoke:(n,o)=>{ if(n==='dwellhub') return dhInvoke(o);   // 056: before the call log and the email log, which other tests count
    logCall('fn:'+n+(o&&o.body&&o.body.mode?':'+o.body.mode:'')); if(n==='property-lookup') return councilInvoke(o); if(n==='appraisal-fetch') return fetchInvoke(o); if(n==='doc-prefill'&&o&&o.body&&['diary_questions','diary_account'].includes(o.body.mode)) return diaryAiInvoke(o.body); if(n==='doc-prefill'&&o&&o.body&&o.body.mode==='buyer_plan') return buyersAiInvoke(o); if(n==='doc-prefill'&&o&&o.body&&o.body.mode==='priorities_prefill') return priPrefillInvoke(o); if(n==='doc-prefill'&&o&&o.body&&['appraisal_report','buyer_check','appraisal_draft'].includes(o.body.mode)) return apprAiInvoke(o); if(n==='offer-public') return offerInvoke(o); if(n==='offer-draft') return draftInvoke(o); if(n==='offer-sign') return signInvoke(o); if(n==='repo-link') return repoLinkInvoke(o); if(n==='doc-prefill'&&o.body&&o.body.mode==='translate'){ const reqs=JSON.parse(localStorage.getItem('trReqs')||'[]'); reqs.push(o.body); localStorage.setItem('trReqs',JSON.stringify(reqs)); const m=localStorage.getItem('translateMode'); if(m==='off') return Promise.resolve({data:null,error:{message:'503',context:{json:async()=>({error:'not_set_up'})}}}); if(m==='noTool') return ok({ok:false,reason:'no_tool',message:"The AI didn't give a usable answer. Try again."}); const src=o.body.sources; const rej=m==='rejectFirst'?[src[0]]:[]; let cutL=[]; let use=src.filter(x=>!rej.includes(x)); if(m==='cutOff'){ const h=src.length>1?Math.floor(src.length/2):0; cutL=src.slice(h); use=src.slice(0,h); } const resp={ok:true,model:o.body.kind==='screens'||o.body.kind==='guide'?'claude-sonnet-5-5':'claude-haiku-5-5',cut_off:m==='cutOff',translations:use.map(x=>({source:x,text:'<'+o.body.lang+'> '+x})),rejected:rej.map(x=>({source:x,reason:'number changed'})).concat(cutL.map(x=>({source:x,reason:'cut off'}))),usage:{input:10,output:10}}; const D=+localStorage.getItem('translateDelay')||0; return D?new Promise(r=>setTimeout(()=>r({data:resp,error:null}),D)):ok(resp); }
    if(n==='notify'&&o&&o.body&&/^ap_/.test(String(o.body.type||''))){ const a=JSON.parse(localStorage.getItem('inv')||'[]');a.push(n+':'+o.body.type);localStorage.setItem('inv',JSON.stringify(a)); return apNotifyInvoke(o.body); }
    if(n==='doc-prefill'){ const mode=localStorage.getItem('prefillMode'); if(mode==='off') return Promise.resolve({data:null,error:{message:'503',context:{json:async()=>({error:'not_set_up'})}}}); return ok({ok:true,skipped:[],result:JSON.parse(localStorage.getItem('prefillResult'))}); }const a=JSON.parse(localStorage.getItem('inv')||'[]');a.push(n+':'+o.body.type);localStorage.setItem('inv',JSON.stringify(a));
    if(n==='notify'&&o.body.type==='form_signed'){ const fm=(DB.property_forms||[]).find(x=>x.id===o.body.form_id); if(fm&&fm.status==='signed'&&(fm.kind==='healthy_homes'||fm.countersigned_at)&&!fm.document_id&&fm.agreement_id===o.body.agreement_id){ const d={id:uid(),property_id:fm.property_id,kind:fm.kind==='healthy_homes'?'Healthy Homes checklist and statement':'Vendor Declaration',name:(fm.kind==='healthy_homes'?'Healthy-Homes-Checklist-and-Statement':'Vendor-Declaration')+'.pdf',path:'properties/'+fm.property_id+'/generated/'+fm.id+'.pdf',source:'generated',created_by:'system',created_at:now(),bucket:'private',folder:'agency'}; (DB.property_documents||=[]).push(d); fm.document_id=d.id; save(); } }
    if(n==='notify'&&o.body.type==='contact') return contactNotify(o.body);
    return ok({ok:true});}},
  storage:{from(b){ if(b===RB) return repoBucket(); if(b===AMB) return apprBucket(); if(b===AVB) return videoBucket(); if(b===SPB) return sitePublicBucket(); if(b===HLB_M) return headerLibBucket(); if(b===SLB) return salesBucket(); return{upload:(p)=>ok({path:p}),createSignedUrl:()=>ok({signedUrl:PNG1})}}},
  auth:{storageKey:'mocksession',   // 060: where the sign-in is kept on the device (the real client's own key), read by the portal opening with no signal
    // 060: mockSessionNetErr = '1': the sign-in refresh fails for want of signal (no session, with an error); mockSessionGone = '1': a plain "no session"
    getSession:()=>{ try{ if(localStorage.getItem('mockSessionNetErr')==='1') return Promise.resolve({data:{session:null},error:{message:'Failed to fetch'}}); if(localStorage.getItem('mockSessionGone')==='1') return ok({session:null}); }catch(_){} return ok({session:S}); },onAuthStateChange(fn){ (window.__authL||=[]).push(fn); },   // a test fires one as the real client would: window.__authL.forEach(f=>f('SIGNED_OUT',null))
    signInWithOtp:o=>{ try{ const l=JSON.parse(localStorage.getItem('otpLog')||'[]'); l.push(o||null); localStorage.setItem('otpLog',JSON.stringify(l)); }catch(_){} return ok({}); },   // otpLog: each sign-in link asked for, with where it brings the person back to
 signOut:async()=>{localStorage.removeItem('mocksession');}}
};}};
})();
