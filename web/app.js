'use strict';
const $=id=>document.getElementById(id);
const panel=$('panel'),box=$('body');
let screen='hide',data={},epoch=0,busy=false,timer,toastTimer,expired=false;
let preview=null, previewBusy=false, previewExit=null, previewGeneration=0;
const money=new Intl.NumberFormat('de-DE',{maximumFractionDigits:0});

function el(tag, value, cls) {
  const node=document.createElement(tag);
  if(value!==undefined) node.textContent=value;
  if(cls) node.className=cls;
  return node;
}
function action(label,fn,secondary=false) {
  const button=el('button',label,secondary?'secondary':'');
  button.type='button';
  button.addEventListener('click',fn);
  return button;
}
function buttons(...children) {const row=el('div',undefined,'actions');row.append(...children);box.append(row);return row;}
const ringPhotos={silber:'ring-silber.webp',gold:'ring-gold.webp',rose:'ring-rose.webp'};
function ringPhoto(id) {
  const img=el('img',undefined,'ring-photo');
  img.alt='';
  img.src='assets/'+(Object.hasOwn(ringPhotos,id)?ringPhotos[id]:ringPhotos.gold);
  return img;
}
const localDate=new Intl.DateTimeFormat('de-DE',{timeZone:'Europe/Berlin',
  year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
function ceremonyDate(value, timestamp) {
  let date;
  if(Number.isFinite(timestamp)&&timestamp>0){
    date=new Date(timestamp*1000);
  }else{
    if(typeof value!=='string')return '';
    const utc=value.match(/^(\d{2})\.(\d{2})\.(\d{4}) (\d{2}):(\d{2}) UTC$/);
    if(!utc)return value;
    const [,day,month,year,hour,minute]=utc;
    date=new Date(year+'-'+month+'-'+day+'T'+hour+':'+minute+':00Z');
  }
  if(!Number.isFinite(date.getTime()))return '';
  const parts=Object.fromEntries(localDate.formatToParts(date).map(({type,value})=>[type,value]));
  return parts.day+'.'+parts.month+'.'+parts.year+', '+parts.hour+':'+parts.minute+' Uhr';
}
function feeNotice(d, fallback) {
  if(!Number.isFinite(d.fee)||d.fee<=0)return;
  const card=el('aside',undefined,'fee');
  const label=el('div',undefined,'fee-caption');
  label.append(el('span','Traugebühr'),el('strong',money.format(d.fee)+' $'));
  card.append(label,el('p',(d.payer||fallback||'Die einladende Person')+' zahlt nach der Trauung per Bank.'));
  box.append(card);
}
function refreshShop() {
  if(screen!=='shop')return;
  box.replaceChildren();
  panel.classList.toggle('is-preview',preview!==null);
  views.shop(data);
}
function clearPreviewUI() {
  previewGeneration++;
  preview=null;previewBusy=false;previewExit=null;
  refreshShop();
}
async function setPreview(ring, closeAfter=false) {
  if(screen!=='shop'||busy)return false;
  if(previewBusy){
    if(ring===false)previewExit=closeAfter?'close':'back';
    return false;
  }
  if(ring!==false&&!data.rings.some(r=>r.id===ring))return false;
  previewBusy=true;
  const before=epoch, generation=previewGeneration;
  $('error').hidden=true;
  try {
    const reply=await fetch('https://'+GetParentResourceName()+'/previewRing',{
      method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},
      body:JSON.stringify({ring})
    });
    if(!reply.ok||!(await reply.json()).ok)throw new Error('preview unavailable');
    if(epoch!==before||generation!==previewGeneration)return false;
    if(ring!==false){clearTimeout(toastTimer);$('toast').hidden=true;}
    preview=ring===false?null:ring;
    refreshShop();
    if(ring!==false)box.querySelector('.preview-nav button')?.focus();
    if(closeAfter)await send('close');
    return true;
  }catch{
    if(epoch===before&&generation===previewGeneration){
      if(ring===false){preview=null;refreshShop();if(closeAfter)await send('close');}
      else toast('Vitrine nicht verfügbar.');
    }
    return false;
  }finally{
    if(epoch===before&&generation===previewGeneration){
      previewBusy=false;
      const next=previewExit;previewExit=null;
      if(next)setPreview(false,next==='close');
    }
  }
}
function cyclePreview(step) {
  const pos=data.rings.findIndex(r=>r.id===preview);
  const next=(pos+step+data.rings.length)%data.rings.length;
  setPreview(data.rings[next].id);
}
function closePanel(isEscape) {
  if(screen==='shop'&&(preview!==null||previewBusy))return setPreview(false,!isEscape);
  if(screen==='hide')return;
  const before=epoch;
  return fetch('https://'+GetParentResourceName()+'/dismiss',{
    method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},
    body:JSON.stringify({screen,id:data.id,step:data.step})
  }).then(async r=>{if(!r.ok||!(await r.json()).ok)throw new Error('Dismiss');})
    .catch(()=>{if(before===epoch)$('error').hidden=false;});
}
const certificateTemplates=Object.freeze({
  skyline:{label:'Los Santos · Skyline',short:'Skyline',color:'#a87a3d'},
  klassisch:{label:'Klassisch · Schwarz-Weiß',short:'Klassisch',color:'#655e66'},
  gold:{label:'Gold',short:'Gold',color:'#a97c35'},
  blueten:{label:'Blüten · Rot und Grün',short:'Blüten',color:'#9b474c'},
  rosen:{label:'Rosen · Rosa',short:'Rosen',color:'#aa687a'}
});
function certificateTemplate(value) {
  return typeof value==='string'&&Object.hasOwn(certificateTemplates,value)?value:'skyline';
}
function certificateArtwork(id, preview=false) {
  const artwork=document.createElementNS('http://www.w3.org/2000/svg','svg');
  artwork.setAttribute('viewBox','0 120 2048 510');
  artwork.setAttribute('aria-hidden','true');
  artwork.setAttribute('class',preview?'certificate-thumb':'certificate-art');
  const template=document.createElementNS(artwork.namespaceURI,'image');
  for(const [key,value] of Object.entries({href:'certificate-'+id+'.png',x:'0',y:'0',width:'2048',height:'1447'}))template.setAttribute(key,value);
  artwork.append(template);
  return artwork;
}
function certificatePicker(defaultTemplate) {
  const group=el('fieldset',undefined,'certificate-choices');
  group.append(el('legend','Urkundenvorlage'));
  const grid=el('div',undefined,'certificate-choice-grid');
  const initial=certificateTemplate(defaultTemplate);
  for(const [id,design] of Object.entries(certificateTemplates)){
    const label=el('label',undefined,'certificate-choice');
    const radio=el('input');radio.type='radio';radio.name='certificate-template';radio.value=id;
    radio.checked=id===initial;radio.setAttribute('aria-label',design.label);
    label.setAttribute('title',design.label);
    label.append(radio,certificateArtwork(id,true),el('span',design.short));grid.append(label);
  }
  group.append(grid);box.append(group);
  return ()=>group.querySelector('input:checked')?.value||'skyline';
}
function certificateParty(name,dateOfBirth) {
  const part=el('div',undefined,'certificate-party');
  part.append(el('strong',name));
  if(typeof dateOfBirth==='string'&&/^(0[1-9]|[12][0-9]|3[01])\.(0[1-9]|1[012])\.[0-9]{4}$/.test(dateOfBirth)){
    part.append(el('small','Geboren am '+dateOfBirth,'certificate-birth'));
  }
  return part;
}
function certificateSignatures(a,b) {
  if(typeof a!=='string'||!a.trim()||typeof b!=='string'||!b.trim())return null;
  const section=el('section',undefined,'certificate-signatures');
  section.append(el('h2','Unterschriften'));
  const line=el('div',undefined,'certificate-signature-grid');
  for(const name of [a,b]){
    const signature=el('div',undefined,'certificate-signature');
    signature.append(el('span',name));
    line.append(signature);
  }
  section.append(line);
  return section;
}
function certificatePaper(d) {
  const paper=el('article',undefined,'certificate-paper');
  paper.className='doc certificate-paper';
  const id=certificateTemplate(d.template);
  paper.style.setProperty('--certificate-accent',certificateTemplates[id].color);
  const artwork=certificateArtwork(id);
  const content=el('div',undefined,'certificate-content');
  const names=el('div',undefined,'certificate-names');
  const afterA=d.afterA||d.first||'';
  const afterB=d.afterB||d.second||'';
  names.append(certificateParty(afterA,d.birthA),el('span','&','certificate-amp'),certificateParty(afterB,d.birthB));
  const metadata=el('dl',undefined,'certificate-details');
  const add=(key,value,wide=false)=>{
    if(!value)return;
    const field=el('div',undefined,wide?'certificate-wide':'');
    field.append(el('dt',key),el('dd',value));metadata.append(field);
  };
  add('Urkundennummer','/');
  add('Traudatum',ceremonyDate(d.date,d.dateTimestamp));
  add('Trauort','San Andreas');
  add('Trauung durch',d.mode==='doj'?d.staff:'Standesamt, San Andreas');
  add('Ausgestellt von','Department of Justice');
  const changes=[];
  if(d.first&&afterA&&d.first!==afterA)changes.push(d.first+' → '+afterA);
  if(d.second&&afterB&&d.second!==afterB)changes.push(d.second+' → '+afterB);
  add('Namensänderung',changes.join(' · '),true);
  content.append(names,metadata);
  const signatures=certificateSignatures(d.signedA,d.signedB);
  if(signatures)content.append(signatures);
  paper.append(artwork,content);
  return paper;
}
function toast(value) {
  clearTimeout(toastTimer);
  $('toast').firstElementChild.textContent=screen==='shop'?'Juwelier':'Standesamt';
  $('toast-text').textContent=value;$('toast').hidden=false;
  toastTimer=setTimeout(()=>$('toast').hidden=true,4200);
}
function setHeader(brand,kicker,title,lead=''){
  $('brand').textContent=brand;$('kicker').textContent=kicker;$('kicker').hidden=!kicker;$('heading').textContent=title;
  $('lead').textContent=lead;$('lead').hidden=!lead;
}
function clock(seconds) {
  if(!Number.isFinite(seconds)||seconds<=0)return;
  $('time').hidden=false;
  const deadline=performance.now()+seconds*1000;
  const tick=()=>{
    const s=Math.max(0,Math.ceil((deadline-performance.now())/1000));
    $('clock').textContent=s ? Math.floor(s/60)+':'+String(s%60).padStart(2,'0') : 'Abgelaufen';
    if(!s){expired=true;clearInterval(timer);box.querySelectorAll('[data-timed]').forEach(node=>node.disabled=true);}
  };
  tick();timer=setInterval(tick,250);
}
function answer(label,value,secondary=false) {
  const button=action(label,()=>send('answer',{value}),secondary);
  button.dataset.timed='';return button;
}
function selectField(label, people) {
  const wrap=el('label',label),select=el('select');
  const prompt=el('option','Person auswählen');prompt.value='';select.append(prompt);
  for(const person of people){const option=el('option',person.name+' · #'+person.id);option.value=person.id;select.append(option);}
  wrap.append(select);box.append(wrap);return select;
}
const views={
  adminMarriages(d){
    setHeader('Hochzeitssystem_Bennet','Privater Testserver · Admin','Aktive Test-Ehen',
      d.total ? 'Wähle die Ehe aus, die du für einen neuen Test zurücksetzen möchtest.' : 'Keine aktiven Test-Ehen.');
    const list=el('div',undefined,'test-marriage-list');
    for(const entry of (Array.isArray(d.entries)?d.entries:[])){
      const row=el('div',undefined,'test-marriage-row'),copy=el('div');
      copy.append(el('span',entry.number,'test-marriage-number'),el('strong',entry.first+' & '+entry.second));
      if(entry.date)copy.append(el('small',ceremonyDate(entry.date)));
      const reset=action('Auswählen',()=>send('adminSelect',{value:entry.number}),true);
      reset.setAttribute('aria-label','Test-Ehe '+entry.number+' auswählen');
      row.append(copy,reset);list.append(row);
    }
    box.append(list);
    if(d.pages>1){
      box.append(el('p','Seite '+d.page+' von '+d.pages,'registry-menu-note'));
      const prev=action('Zurück',()=>send('adminList',{value:d.page-1}),true);
      const next=action('Weiter',()=>send('adminList',{value:d.page+1}),true);
      if(d.page>1 && d.page<d.pages)buttons(prev,next);
      else if(d.page>1)buttons(prev);
      else buttons(next);
    }
  },
  adminMarriageConfirm(d){
    const e=d.entry||{};
    setHeader('Hochzeitssystem_Bennet','Privater Testserver · Admin','Test-Ehe zurücksetzen?',
      'Die Ringe werden abgelegt, und die alte Urkunde verschwindet aus dem Spielmenü. Namen und Kontostände bleiben unverändert.');
    const detail=el('div',undefined,'test-marriage-row'),copy=el('div');
    copy.append(el('span',e.number,'test-marriage-number'),el('strong',e.first+' & '+e.second));
    detail.append(copy);box.append(detail);
    buttons(action('Zur Liste',()=>send('adminList',{value:1}),true),
       action('Test-Ehe zurücksetzen',()=>send('adminConfirm')));
  },
  hub(d){
    setHeader('Standesamt','','Eheinformationen');
    const actions=el('div',undefined,'registry-menu');
    if(!d.hasCertificate){
      actions.append(action('Trauung beginnen',()=>send('newCeremony')),action('Route zum Juwelier',()=>send('gpsShop'),true));
    }else{
      actions.append(action('Heiratsurkunde ansehen',()=>send('certificate')));
      if(d.hasRing)actions.append(action(d.ringWorn?'Ehering ablegen':'Ehering anlegen',()=>send('toggleRing'),true));
      actions.append(action('Ehestatus',()=>send('newCeremony'),true));
    }
    box.append(actions);
  },
  abort(){
    setHeader('Standesamt','','Trauung abbrechen?','Es wird nichts abgebucht.');
    buttons(action('Weiter warten',()=>send('continueWaiting'),true),action('Trauung abbrechen',()=>send('abortWedding')));
  },
  shop(d){
    if(preview!==null){
      const ring=d.rings.find(r=>r.id===preview);
      if(!ring){preview=null;panel.classList.remove('is-preview');return views.shop(d);}
      setHeader('Juwelier','Vitrine',ring.name,money.format(ring.cost)+' $');
      const nav=el('div',undefined,'preview-nav');
      const prev=action('‹',()=>cyclePreview(-1),true),next=action('›',()=>cyclePreview(1),true);
      prev.setAttribute('aria-label','Vorherige Schatulle');next.setAttribute('aria-label','Nächste Schatulle');
      nav.append(prev,el('span',(d.rings.indexOf(ring)+1)+' / '+d.rings.length),next);
      const buy=action(ring.owned?'Im Inventar':'Kaufen',async()=>{if(await setPreview(false))await send('buy',{value:ring.id});});
      if(ring.owned)buy.disabled=true;
      box.append(nav);
      buttons(action('Zurück',()=>setPreview(false),true),buy);
      return;
    }
    setHeader('Juwelier','','Eheringe');
    const grid=el('div',undefined,'rings');
    for(const ring of d.rings){
      const card=el('article',undefined,'ring');
      const buy=action(ring.owned?'Im Inventar':'Kaufen',()=>send('buy',{value:ring.id}));
      const inspect=action('Ansehen',()=>setPreview(ring.id),true);
      const cost=el('span',money.format(ring.cost)+' $','cost');
      if(ring.owned){buy.disabled=true;buy.dataset.owned='';}
      buy.setAttribute('aria-label',ring.owned?ring.name+' im Inventar':ring.name+' kaufen für '+cost.textContent);
      inspect.setAttribute('aria-label',ring.name+' ansehen');
      const copy=el('div',undefined,'ring-copy');copy.append(el('h2',ring.name));
      const purchase=el('div',undefined,'ring-buy'),links=el('div',undefined,'ring-buttons');links.append(inspect,buy);purchase.append(cost,links);
      card.append(ringPhoto(ring.id),copy,purchase);
      grid.append(card);
    }
    box.append(grid);
    buttons(action('Route zum Standesamt',()=>send('gpsChapel'),true));
  },
  select(d){
    setHeader(d.mode==='doj'?'Department of Justice':'Standesamt','','Trauung vorbereiten');
    feeNotice(d,d.npc?'Die einladende Person':'Person 1');
    if(!d.people.length){box.append(el('p','Niemand zum Einladen in der Nähe.'));return;}
    const a=d.npc?null:selectField('Person 1',d.people);
    const b=selectField(d.npc?'Partner oder Partnerin':'Person 2',d.people);
    const selectedTemplate=certificatePicker(d.template);
    buttons(action('Einladung senden',()=>{
      if(!b.value||(a&&(!a.value||a.value===b.value))) return toast(a?'Wähle zwei verschiedene Personen aus.':'Wähle eine Person aus.');
      send('start',{a:a?Number(a.value):0,b:Number(b.value),template:selectedTemplate()});
    }));
  },
  ringChoice(d){
    setHeader('Standesamt','','Eheringe auswählen');
    const list=el('div',undefined,'ring-choices');
    for(const ring of (Array.isArray(d.rings)?d.rings:[])){
      const opt=action('',()=>send('answer',{value:ring.id}),true);
      opt.dataset.timed='';
      opt.setAttribute('aria-label',ring.name+' auswählen');
      const labels=el('span',undefined,'ring-choice-labels');
      labels.append(el('strong',ring.name));
      opt.append(ringPhoto(ring.id),labels);
      list.append(opt);
    }
    box.append(list);
  },
  invite(d){
    const variant=d.ring;
    setHeader(d.mode==='doj'?'Department of Justice':'Standesamt','Einladung',d.partner+' möchte dich heiraten.','Eheringe: '+variant);
    feeNotice(d,d.partner);
    buttons(answer('Ablehnen','no',true),answer('Annehmen','yes'));
  },
  vow(d){
    setHeader(d.officer,'Trauung '+d.order+'/2',d.who+', möchtest du '+d.partner+' zur Ehepartnerin oder zum Ehepartner nehmen?','');
    feeNotice(d);
    buttons(answer('Nein','no',true),answer('Ja, ich will','yes'));
  },
  wait(d){
    setHeader('Standesamt','Trauung',d.text);
    buttons(action('Trauung abbrechen',()=>send('confirmAbort'),true));
  },
  names(d){
    setHeader(d.mode==='doj'?'Department of Justice':'Standesamt','','Nachnamen wählen',d.retry?'Die Auswahl stimmt nicht überein. Wählt noch einmal.':'Beide müssen dieselbe Auswahl bestätigen.');
    feeNotice(d);
    const form=el('form'),choices=el('div',undefined,'choices');
    for(const opt of d.options){
      const row=el('div',undefined,'option'),label=el('label'),input=el('input');
      input.type='radio';input.name='name-choice';input.value=opt.id;input.required=true;
      label.append(input,document.createTextNode(opt.label));
      row.append(label,el('p',opt.a+' & '+opt.b));choices.append(row);
    }
    const row=el('div',undefined,'actions'),sign=el('button','Unterschreiben');
    sign.type='submit';sign.dataset.timed='';row.append(sign);form.append(choices,row);box.append(form);
    form.addEventListener('submit',e=>{e.preventDefault();const choice=new FormData(form).get('name-choice');if(choice)send('answer',{value:choice});});
  },
  review(d){
    setHeader('Department of Justice','','Trauung beurkunden','Beide haben unterschrieben. Prüfe die Namen.');
    const choices=el('div',undefined,'choices');
    for(const [prior,current] of [[d.beforeA,d.afterA],[d.beforeB,d.afterB]]){
      const row=el('div',undefined,'option');
      row.append(el('strong',current),el('p','Vor der Trauung: '+prior));choices.append(row);
    }
    box.append(choices);feeNotice(d);
    const seal=action('Trauung beurkunden',()=>send('seal'));seal.dataset.timed='';
    buttons(action('Abbrechen',()=>send('close'),true),seal);
  },
  complete(d){
    setHeader('Standesamt','','Ihr seid verheiratet.');
    buttons(action('Eheinformationen',()=>send('openHub'),true),action('Urkunde ansehen',()=>send('certificate')));
  },
  certificate(d){
    setHeader('Standesamt','','Heiratsurkunde');
    box.append(certificatePaper(d));
    const close=action('Schließen',()=>send('close'),d.canAnnounce===true);
    if(d.canAnnounce===true){
      const announce=action('Bekanntgabe senden',async()=>{
        if(await send('announce',{value:d.number}))announce.disabled=true;
      });
      buttons(close,announce);
    }else buttons(action('Eheinformationen',()=>send('openHub'),true),close);
  }
};
function render(message) {
  if(message.previewEnded===true){clearPreviewUI();return;}
  if(message.toast){toast(message.toast);return;}
  if(message.screen!=='hide'&&!Object.hasOwn(views,message.screen))return;
  screen=message.screen;data=message.data||{};epoch++;busy=false;expired=false;clearInterval(timer);
  preview=null;previewBusy=false;previewExit=null;previewGeneration++;
  panel.className='panel-'+screen;panel.hidden=screen==='hide';$('close').hidden=screen==='wait';
  $('error').hidden=true;$('time').hidden=true;box.replaceChildren();
  if(screen==='hide')return;
  views[screen](data);clock(data.seconds);
  if(screen!=='wait')$('heading').focus();
}
async function send(action,fields={}) {
  if(busy||screen==='hide'||(expired&&(action==='answer'||action==='seal')))return;
  const before=epoch;busy=true;$('error').hidden=true;
  const controls=[...panel.querySelectorAll('button:not(:disabled):not(#close)')];controls.forEach(b=>b.disabled=true);
  try{
    const reply=await fetch('https://'+GetParentResourceName()+'/action',{
      method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},
      body:JSON.stringify({screen,id:data.id,step:data.step,action,...fields})
    });
    if(!reply.ok||!(await reply.json()).ok)throw new Error('NUI callback');
    return true;
  }catch{if(before===epoch)$('error').hidden=false;return false;}
  finally{
    if(before===epoch){
      busy=false;controls.forEach(b=>{b.disabled=expired&&Object.hasOwn(b.dataset,'timed');});
    }
  }
}
$('close').addEventListener('click',()=>closePanel(false));
window.addEventListener('keydown',e=>{if(e.key==='Escape'&&screen!=='hide'){e.preventDefault();closePanel(true);}});
window.addEventListener('message',({data:message})=>{if(message&&typeof message==='object')render(message);});
