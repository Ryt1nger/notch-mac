const $=id=>document.getElementById(id);
const send=(name,value)=>window.browser.command(name,value);
let active;
window.browser.onState(s=>{
  active=s.active;
  const tabs=$('tabs');tabs.replaceChildren();
  for(const t of s.tabs){const row=document.createElement('div');row.className='tab'+(t.id===active?' active':'');const title=document.createElement('span');title.className='title';title.textContent=t.title;row.append(title);row.onclick=()=>send('select',t.id);const close=document.createElement('button');close.className='close';close.textContent='×';close.setAttribute('aria-label','Закрыть вкладку');close.onclick=e=>{e.stopPropagation();send('close',t.id);};row.append(close);tabs.append(row);}
  if(document.activeElement!==$('address'))$('address').value=s.url;
  $('back').disabled=!s.back;$('forward').disabled=!s.forward;
});
for(const name of ['new','back','forward','reload'])$(name).onclick=()=>send(name);
$('nav').onsubmit=e=>{e.preventDefault();send('go',$('address').value);$('address').blur();};
document.addEventListener('keydown',e=>{if(!e.metaKey)return;if(e.key==='l'){e.preventDefault();$('address').focus();$('address').select();}if(e.key==='t'){e.preventDefault();send('new');}if(e.key==='w'){e.preventDefault();send('close',active);}});
send('state');

$('downloads').onclick=()=>send('downloads');
$('close-downloads').onclick=()=>send('downloads');
window.browser.onDownloadsVisible(visible=>{$('download-panel').hidden=!visible;});
function size(n){if(!Number.isFinite(n)||n<0)return '—';const units=['Б','КБ','МБ','ГБ'];let i=0;while(n>=1024&&i<3){n/=1024;i++;}return n.toLocaleString('ru-RU',{maximumFractionDigits:i===0?0:1})+' '+units[i];}
window.browser.onDownloads(rows=>{
  const list=$('download-list');list.replaceChildren();
  $('downloads').classList.toggle('busy',rows.some(r=>['progressing','paused','interrupted'].includes(r.status)));
  if(!rows.length){const empty=document.createElement('p');empty.className='empty';empty.textContent='Загрузок пока нет';list.append(empty);return;}
  for(const r of rows){
    const row=document.createElement('section');row.className='download-row';
    const title=document.createElement('strong');title.textContent=r.name;row.append(title);
    const status=document.createElement('p');const labels={completed:'Готово',cancelled:'Отменено',failed:'Не завершено',paused:'Пауза',interrupted:'Прервано',progressing:'Загрузка'};
    status.textContent=(labels[r.status]||r.status)+' · '+size(r.received)+(r.total>0?' / '+size(r.total):'')+(r.speed>0?' · '+size(r.speed)+'/с':'');row.append(status);
    if(['progressing','paused','interrupted'].includes(r.status)){
      const bar=document.createElement('progress');if(r.total>0){bar.max=r.total;bar.value=Math.min(r.total,r.received);}row.append(bar);
    }
    const actions=document.createElement('div');actions.className='download-actions';
    function button(label,action){const b=document.createElement('button');b.textContent=label;b.onclick=()=>send('download-action',{id:r.id,action});actions.append(b);}
    if(r.status==='progressing')button('Пауза','pause');
    if(['paused','interrupted'].includes(r.status)&&r.canResume)button('Продолжить','resume');
    if(['progressing','paused','interrupted'].includes(r.status))button('Отмена','cancel');
    else{if(r.status==='completed'){if(r.canPreview)button('Открыть','preview');button('В Finder','reveal');}button('Убрать из списка','forget');}
    row.append(actions);list.append(row);
  }
});

$('open-media').onclick=()=>send('open-media');
document.addEventListener('keydown',e=>{if(e.metaKey&&e.key==='o'){e.preventDefault();send('open-media');}});

$('fullscreen-window').onclick=()=>send('fullscreen-window');
