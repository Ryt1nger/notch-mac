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
