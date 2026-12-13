'use strict';
const {app, BrowserWindow, WebContentsView, ipcMain, session, Menu, dialog, shell, protocol} = require('electron');
const path = require('node:path');
const fs = require('node:fs');
const {registerMediaScheme,createMediaViewer,extensions}=require('./media-viewer');
registerMediaScheme(protocol);
app.setName('Notch Browser');
app.setPath('userData', path.join(app.getPath('appData'), 'Notch Browser'));
let home = 'https://www.google.com/';
const smoke = process.argv.includes('--notch-browser-smoke');
if(smoke) app.setPath('userData', fs.mkdtempSync(path.join(app.getPath('temp'), 'notch-browser-smoke-')));
const stateFile = path.join(app.getPath('userData'), 'tabs.json');
const parent = Number(process.argv.find(s => s.startsWith('--notch-parent='))?.split('=')[1]);
let win, current, tabs = [], serial = 0, quitting = false;
const chromeHeight = 83;
let downloads, downloadsVisible = false, mediaViewer;
let fullscreenTab=null, ownsSimpleFullscreen=false;
const partition = 'persist:notch-browser';
function httpURL(value) {
  try { const u = new URL(value); return ['http:', 'https:'].includes(u.protocol) && !u.username && !u.password ? u.href : null; } catch { return null; }
}
function address(value) {
  const s = String(value).trim();
  if (!s || s.length > 4096) return null;
  if (/^[a-z][a-z0-9+.-]*:/i.test(s)) return httpURL(s);
  if (!/\s/.test(s) && s.includes('.')) return httpURL('https://' + s);
  return 'https://www.google.com/search?q=' + encodeURIComponent(s);
}
function save() {
  try { fs.mkdirSync(path.dirname(stateFile), {recursive:true}); fs.writeFileSync(stateFile, JSON.stringify({urls:tabs.filter(t=>!t.media).map(t=>httpURL(t.view.webContents.getURL()) || t.url || home), index:Math.max(0,tabs.filter(t=>!t.media).indexOf(current))}), {mode:0o600}); } catch {}
}
function notify() {
  if (!win || win.isDestroyed()) return;
  win.webContents.send('browser:state', {tabs: tabs.map(t=>({id:t.id,title:t.media?.name||t.view.webContents.getTitle()||'Новая вкладка'})), active:current?.id, url:current?.media?('Локальный файл: '+current.media.name):(current?.view.webContents.getURL()||current?.url||''), back:!current?.media&&current?.view.webContents.navigationHistory.canGoBack(), forward:!current?.media&&current?.view.webContents.navigationHistory.canGoForward()});
}
function layout() {
  if (!win || !current) return;
  const [width,height] = win.getContentSize();
  if(fullscreenTab===current){
    current.view.setBounds({x:0,y:0,width,height});
    return;
  }
  current.view.setBounds({x:0,y:chromeHeight,width:Math.max(1,width-(downloadsVisible?Math.min(340,Math.floor(width*.55)):0)),height:Math.max(1,height-chromeHeight)});
}
function fullscreenAllowed(wc,permission){
  return permission==='fullscreen'&&!!win&&!win.isDestroyed()&&!!current&&current.view.webContents===wc&&(smoke||win.isVisible());
}
function installFullscreenPermissions(ses){
  ses.setPermissionRequestHandler((wc,permission,callback)=>callback(fullscreenAllowed(wc,permission)));
  ses.setPermissionCheckHandler((wc,permission)=>fullscreenAllowed(wc,permission));
}
function restoreFullscreen(t){
  if(fullscreenTab!==t)return;
  fullscreenTab=null;
  if(win&&!win.isDestroyed()){
    if(ownsSimpleFullscreen&&win.isSimpleFullScreen())win.setSimpleFullScreen(false);
    ownsSimpleFullscreen=false;
    layout();
  }
}
function exitFullscreen(t=fullscreenTab){
  if(!t||fullscreenTab!==t)return;
  const wc=t.view.webContents;
  if(!wc.isDestroyed())wc.executeJavaScript("document.fullscreenElement ? document.exitFullscreen().catch(()=>{}) : undefined").catch(()=>{});
  restoreFullscreen(t);
}
function connectFullscreen(t){
  const wc=t.view.webContents;
  wc.on('enter-html-full-screen',()=>{
    if(!fullscreenAllowed(wc,'fullscreen')){
      wc.executeJavaScript("document.fullscreenElement ? document.exitFullscreen().catch(()=>{}) : undefined").catch(()=>{});
      return;
    }
    if(fullscreenTab&&fullscreenTab!==t)exitFullscreen();
    if(fullscreenTab===t)return;
    fullscreenTab=t;
    ownsSimpleFullscreen=!win.isFullScreen()&&!win.isSimpleFullScreen();
    if(ownsSimpleFullscreen)win.setSimpleFullScreen(true);
    layout();
    wc.focus();
  });
  wc.on('leave-html-full-screen',()=>restoreFullscreen(t));
  wc.on('before-input-event',(event,input)=>{
    if(input.type==='keyDown'&&input.key==='Escape'&&fullscreenTab===t){
      event.preventDefault();
      exitFullscreen(t);
    }
  });
  wc.on('did-start-navigation',(_event,details)=>{
    if(details?.isMainFrame&&!details.isSameDocument&&fullscreenTab===t)exitFullscreen(t);
  });
  wc.on('render-process-gone',()=>restoreFullscreen(t));
  wc.on('destroyed',()=>restoreFullscreen(t));
}
function select(t) {
  if (!t || !win) return;
  if(fullscreenTab&&fullscreenTab!==t)exitFullscreen();
  if (current) win.contentView.removeChildView(current.view);
  current=t; win.contentView.addChildView(t.view); layout(); notify(); save();
}
function create(url=home, activate=true) {
  if(tabs.length >= 30) return;
  const target=httpURL(url)||home;
  const view=new WebContentsView({webPreferences:{partition,sandbox:true,contextIsolation:true,nodeIntegration:false,webSecurity:true,webviewTag:false,disableHtmlFullscreenWindowResize:true}});
  const t={id:++serial,view,url:target}; tabs.push(t);connectFullscreen(t);
  const wc=view.webContents;
  wc.on('will-navigate',(e,u)=>{if(!httpURL(u))e.preventDefault();});
  wc.on('will-redirect',(e,u)=>{if(!httpURL(u))e.preventDefault();});
  wc.setWindowOpenHandler(({url})=>{if(httpURL(url))create(url);return {action:'deny'};});
  for(const event of ['did-navigate','did-navigate-in-page','page-title-updated','did-stop-loading']) wc.on(event,()=>{notify();save();});
  wc.on('render-process-gone',()=>notify());
  wc.loadURL(target).catch(()=>{});
  if(activate)select(t);
  return t;
}
async function openMedia(file){
  if(!win||win.isDestroyed()||tabs.length>=30)return null;
  let media;
  try{
    media=await mediaViewer.prepare(file);
    if(!win||win.isDestroyed()||tabs.length>=30){media.release();return null;}
    const view=new WebContentsView({webPreferences:{session:mediaViewer.session,sandbox:true,contextIsolation:true,nodeIntegration:false,webSecurity:true,webviewTag:false,plugins:false,disableHtmlFullscreenWindowResize:true}});
    const wc=view.webContents;
    const t={id:++serial,view,media};tabs.push(t);connectFullscreen(t);
    wc.on('will-navigate',e=>e.preventDefault());
    wc.on('will-redirect',e=>e.preventDefault());
    wc.setWindowOpenHandler(()=>({action:'deny'}));
    wc.on('destroyed',media.release);
    select(t);
    try{await wc.loadURL(media.url);}catch(error){if(tabs.includes(t))closeTab(t);throw error;}
    return t;
  }catch(error){
    media?.release();
    if(smoke)throw error;
    if(win&&!win.isDestroyed())await dialog.showMessageBox(win,{type:'warning',message:'Не удалось открыть медиафайл',detail:String(error.message||error)});
    return null;
  }
}
async function chooseMedia(){
  if(!win||win.isDestroyed())return;
  const result=await dialog.showOpenDialog(win,{title:'Открыть медиафайл',properties:['openFile'],filters:[{name:'Фото, видео и аудио',extensions}]});
  if(!result.canceled&&result.filePaths.length)await openMedia(result.filePaths[0]);
}
function closeTab(t) {
  if(!t)return;
  if(fullscreenTab===t)exitFullscreen(t);
  const i=tabs.indexOf(t);
  if(current===t){win.contentView.removeChildView(t.view);current=null;}
  tabs.splice(i,1); t.media?.release(); t.view.webContents.close();
  if(!tabs.length)create(); else if(!current)select(tabs[Math.min(i,tabs.length-1)]);
  notify();save();
}
function show() { if(win&&!win.isDestroyed()){win.show();win.focus();} }
function validSender(e) {return win&&!win.isDestroyed()&&e.sender===win.webContents&&e.senderFrame===win.webContents.mainFrame;}
function init() {
  if(app.dock)app.dock.hide();
  win=new BrowserWindow({width:1060,height:740,minWidth:580,minHeight:360,show:false,title:'Notch Browser',backgroundColor:'#151517',titleBarStyle:'hiddenInset',webPreferences:{preload:path.join(__dirname,'preload.js'),sandbox:true,contextIsolation:true,nodeIntegration:false,webSecurity:true}});
  win.webContents.on('will-navigate',e=>e.preventDefault());
  win.webContents.setWindowOpenHandler(()=>({action:'deny'}));
  win.on('resize',layout);
  win.on('enter-full-screen',layout);
  win.on('leave-full-screen',()=>{if(fullscreenTab&&!ownsSimpleFullscreen)exitFullscreen();layout();});
  win.on('hide',()=>exitFullscreen());
  win.on('close',e=>{if(!quitting){e.preventDefault();exitFullscreen();save();win.hide();}});
  win.on('closed',()=>{for(const t of tabs)t.view.webContents.close();tabs=[];current=null;win=null;});
  win.webContents.on('did-finish-load',()=>{notify();downloads?.publish();});
  mediaViewer=createMediaViewer(session);
  installFullscreenPermissions(mediaViewer.session);
  const ses=session.fromPartition(partition);
  installFullscreenPermissions(ses);
  downloads = require('./downloads').createDownloads({
    app, shell, session:ses, smoke,
    openMedia:file=>{void openMedia(file);},
    send: rows=>{if(win&&!win.isDestroyed())win.webContents.send('browser:downloads',rows);},
    started:()=>{if(!smoke&&win?.isVisible()){downloadsVisible=true;layout();win.webContents.send('browser:downloads-visible',true);}},
  });
  let restored;
  try { restored=JSON.parse(fs.readFileSync(stateFile,'utf8')); }catch{}
  const urls=Array.isArray(restored?.urls)?restored.urls.filter(u=>httpURL(u)).slice(0,30):[];
  if(urls.length){for(const u of urls)create(u,false);select(tabs[Math.min(tabs.length-1,Math.max(0,Number(restored.index)||0))]);}else create();
  win.loadFile(path.join(__dirname,'index.html'));
  if(!smoke)win.once('ready-to-show',show);
  Menu.setApplicationMenu(Menu.buildFromTemplate([{label:'Notch Browser',submenu:[{role:'quit'}]},{label:'Правка',submenu:[{role:'undo'},{role:'redo'},{role:'cut'},{role:'copy'},{role:'paste'},{role:'selectAll'}]}]));
}
ipcMain.on('browser:command',(e,command,value)=>{
  if(!validSender(e))return;
  const wc=current?.view.webContents;
  switch(command){
    case 'state':notify();downloads?.publish();break;
    case 'downloads':downloadsVisible=!downloadsVisible;layout();win.webContents.send('browser:downloads-visible',downloadsVisible);downloads?.publish();break;
    case 'download-action':if(value&&typeof value==='object')downloads?.action(value.id,value.action);break;
    case 'fullscreen-window':if(fullscreenTab)exitFullscreen();else if(win.isSimpleFullScreen())win.setSimpleFullScreen(false);else win.setSimpleFullScreen(true);break;
    case 'open-media':void chooseMedia().catch(console.error);break;
    case 'new':create();break;
    case 'select':select(tabs.find(t=>t.id===value));break;
    case 'close':closeTab(tabs.find(t=>t.id===value));break;
    case 'go':{const u=address(value);if(u&&wc){if(current?.media)create(u);else wc.loadURL(u).catch(()=>{});}break;}
    case 'back':if(!current?.media&&wc?.navigationHistory.canGoBack())wc.navigationHistory.goBack();break;
    case 'forward':if(!current?.media&&wc?.navigationHistory.canGoForward())wc.navigationHistory.goForward();break;
    case 'reload':wc?.reload();break;
  }
});
if(!app.requestSingleInstanceLock()){app.quit();}else{
  app.on('second-instance',show);app.on('activate',show);
  app.on('before-quit',()=>{quitting=true;save();downloads?.persist();});
  app.whenReady().then(async()=>{
    if(!smoke){init();return;}
    const payload=Buffer.from('Notch download smoke test');
    const server=require('node:http').createServer((req,res)=>{
      if(req.url==='/download'){res.writeHead(200,{'Content-Type':'application/octet-stream','Content-Disposition':'attachment; filename="notch-smoke.txt"','Content-Length':payload.length});res.end(payload);return;}
      res.writeHead(200,{'Content-Type':'text/html'});res.end('<title>Notch Chromium Smoke</title><video id="test-video" controls></video>');
    });
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    home='http://127.0.0.1:'+server.address().port+'/';
    init();
    const wc=current.view.webContents;
    function finish(code){
      console.log(code===0?'Notch browser smoke passed':'Notch browser smoke failed');
      server.close();app.exit(code);
    }
    let requested=false;
    const check=()=>{
      if(requested||wc.getTitle()!=='Notch Chromium Smoke'||wc.getURL()!==home)return;
      requested=true;
      downloads.onComplete=async(record)=>{
        try{
          if(record.status!=='completed'||!fs.readFileSync(record.path).equals(payload))throw Error('download bytes mismatch');
          console.log('Notch download smoke passed');
          async function checkFullscreen(tab,selector){
            const contents=tab.view.webContents;
            const entered=new Promise(resolve=>contents.once('enter-html-full-screen',resolve));
            await contents.executeJavaScript("document.querySelector("+JSON.stringify(selector)+").requestFullscreen()",true);
            await entered;
            const bounds=tab.view.getBounds(),[w,h]=win.getContentSize();
            if(fullscreenTab!==tab||bounds.x!==0||bounds.y!==0||bounds.width!==w||bounds.height!==h||(!win.isSimpleFullScreen()&&!win.isFullScreen()))throw Error('fullscreen viewport not expanded');
            const left=new Promise(resolve=>contents.once('leave-html-full-screen',resolve));
            await contents.executeJavaScript("document.exitFullscreen()");
            await left;
            if(fullscreenTab||tab.view.getBounds().y!==chromeHeight)throw Error('fullscreen layout not restored');
          }
          win.show();
          await checkFullscreen(current,'video');
          console.log('Notch web video fullscreen smoke passed');
          const picture=path.join(app.getPath('userData'),'smoke.png');
          fs.writeFileSync(picture,Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=','base64'));
          const tab=await openMedia(picture);
          if(!tab)throw Error('preview tab missing');
          const ok=await tab.view.webContents.executeJavaScript("new Promise(resolve=>{const img=document.querySelector('img');if(!img)return resolve(false);if(img.complete)return resolve(img.naturalWidth===1);img.addEventListener('load',()=>resolve(img.naturalWidth===1),{once:true});img.addEventListener('error',()=>resolve(false),{once:true});})");
          if(!ok)throw Error('image preview failed');
          const forbidden=await mediaViewer.session.fetch(tab.media.url.replace('/index','/arbitrary')).then(r=>r.status);
          if(forbidden!==404)throw Error('unexpected resource accessible');
          closeTab(tab);
          console.log('Notch media preview smoke passed');
          const movie=path.join(app.getPath('userData'),'smoke.webm');
          fs.writeFileSync(movie,Buffer.alloc(0));
          const videoTab=await openMedia(movie);
          if(!videoTab)throw Error('video preview tab missing');
          await checkFullscreen(videoTab,'video');
          closeTab(videoTab);
          console.log('Notch local video fullscreen smoke passed');finish(0);
        }catch(error){console.error(error);finish(1);}
      };
      wc.downloadURL(home+'download');
    };
    wc.on('did-finish-load',check);
    check();
    setTimeout(()=>finish(1),40000).unref();
  }).catch(err=>{console.error(err);app.exit(1);});
  if(Number.isSafeInteger(parent)&&parent>1)setInterval(()=>{try{process.kill(parent,0);}catch{app.quit();}},3000).unref();
}
