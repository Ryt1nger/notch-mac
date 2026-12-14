'use strict';
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const {Readable}=require('node:stream');
const mime=Object.freeze({
  png:'image/png',jpg:'image/jpeg',jpeg:'image/jpeg',gif:'image/gif',webp:'image/webp',avif:'image/avif',bmp:'image/bmp',ico:'image/x-icon',
  mp4:'video/mp4',m4v:'video/mp4',webm:'video/webm',mov:'video/quicktime',ogv:'video/ogg',
  mp3:'audio/mpeg',m4a:'audio/mp4',aac:'audio/aac',wav:'audio/wav',flac:'audio/flac',ogg:'audio/ogg',opus:'audio/ogg'
});
const extensions=Object.keys(mime);
function typeFor(file){return mime[path.extname(file).slice(1).toLowerCase()]||null;}
function registerMediaScheme(protocol){
  protocol.registerSchemesAsPrivileged([{scheme:'notch-media',privileges:{standard:true,secure:true,supportFetchAPI:true,stream:true}}]);
}
function escapeHTML(s){return s.replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);}
function parseRange(value,size){
  if(!value)return {start:0,end:size-1,partial:false};
  const m=/^bytes=(\d*)-(\d*)$/.exec(value);
  if(!m||(!m[1]&&!m[2])||size===0)return null;
  let start,end;
  if(!m[1]){const n=Number(m[2]);if(!Number.isSafeInteger(n)||n<=0)return null;start=Math.max(0,size-n);end=size-1;}
  else{start=Number(m[1]);end=m[2]?Math.min(Number(m[2]),size-1):size-1;}
  if(!Number.isSafeInteger(start)||!Number.isSafeInteger(end)||start<0||start>=size||end<start)return null;
  return {start,end,partial:true};
}
const security={
  'Content-Security-Policy':"default-src 'none'; img-src 'self'; media-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  'X-Content-Type-Options':'nosniff',
  'Referrer-Policy':'no-referrer',
  'Cache-Control':'no-store'
};
function page(record){
  const name=escapeHTML(record.name);
  const el=record.type.startsWith('image/')?'<img src="content" alt="Медиафайл">':record.type.startsWith('video/')?'<video src="content" controls playsinline preload="metadata"></video>':'<audio src="content" controls preload="metadata"></audio>';
  return '<!doctype html><html lang="ru"><meta charset="utf-8"><title>'+name+'</title><style>*{box-sizing:border-box}body{margin:0;background:#111113;color:#eee;font:13px -apple-system,sans-serif;display:flex;flex-direction:column;height:100vh}header{padding:14px 20px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;border-bottom:1px solid #29292d}main{min-height:0;flex:1;display:grid;place-items:center;padding:18px}img,video{max-width:100%;max-height:100%;min-height:0;object-fit:contain}video:fullscreen{width:100%;height:100%;max-width:none;max-height:none;object-fit:contain;background:#000}audio{width:min(90%,560px)}footer{color:#999;text-align:center;padding:10px;font-size:11px}</style><header>'+name+'</header><main>'+el+'</main><footer>Локальный файл · Notch</footer></html>';
}
function createMediaViewer(sessions){
  const session=sessions.fromPartition('notch-local-media',{cache:false});
  const files=new Map();
  session.setPermissionRequestHandler((_wc,_permission,callback)=>callback(false));
  session.setPermissionCheckHandler(()=>false);
  session.webRequest.onBeforeRequest((details,callback)=>callback({cancel:!details.url.startsWith('notch-media://')}));
  session.on('will-download',event=>event.preventDefault());
  session.protocol.handle('notch-media',async request=>{
    try{
      const url=new URL(request.url);
      const record=files.get(url.hostname);
      if(!record||url.search||url.hash||!['GET','HEAD'].includes(request.method))return new Response(null,{status:404});
      if(url.pathname==='/index')return new Response(request.method==='HEAD'?null:page(record),{headers:{...security,'Content-Type':'text/html; charset=utf-8'}});
      if(url.pathname!=='/content')return new Response(null,{status:404});
      const handle=await fs.promises.open(record.file,fs.constants.O_RDONLY|fs.constants.O_NOFOLLOW|fs.constants.O_NONBLOCK);
      try{
        const stat=await handle.stat();
        if(!stat.isFile()||stat.dev!==record.dev||stat.ino!==record.ino){await handle.close();return new Response(null,{status:404});}
        const range=parseRange(request.headers.get('range'),stat.size);
        if(!range){await handle.close();return new Response(null,{status:416,headers:{'Content-Range':'bytes */'+stat.size}});}
        const headers={...security,'Content-Type':record.type,'Accept-Ranges':'bytes','Content-Length':String(range.end-range.start+1)};
        if(range.partial)headers['Content-Range']='bytes '+range.start+'-'+range.end+'/'+stat.size;
        if(request.method==='HEAD'||stat.size===0){await handle.close();return new Response(null,{status:range.partial?206:200,headers});}
        const stream=handle.createReadStream({start:range.start,end:range.end,autoClose:true});
        return new Response(Readable.toWeb(stream),{status:range.partial?206:200,headers});
      }catch(error){await handle.close().catch(()=>{});throw error;}
    }catch{return new Response(null,{status:404});}
  });
  async function prepare(file){
    const type=typeFor(file);
    if(!type||!path.isAbsolute(file))throw Error('Этот формат не поддерживается.');
    const real=await fs.promises.realpath(file);
    const stat=await fs.promises.stat(real);
    if(!stat.isFile())throw Error('Выберите обычный файл.');
    const id=crypto.randomBytes(24).toString('hex');
    const record={file:real,type,name:path.basename(file),dev:stat.dev,ino:stat.ino};
    files.set(id,record);
    return {name:record.name,url:'notch-media://'+id+'/index',release:()=>files.delete(id)};
  }
  return {session,prepare};
}
module.exports={registerMediaScheme,createMediaViewer,extensions,typeFor,parseRange};
