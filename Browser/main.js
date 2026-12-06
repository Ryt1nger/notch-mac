'use strict';
const {app, BrowserWindow, WebContentsView, ipcMain, session, Menu, dialog} = require('electron');
const path = require('node:path');
const fs = require('node:fs');
app.setName('Notch Browser');
app.setPath('userData', path.join(app.getPath('appData'), 'Notch Browser'));
let home = 'https://www.google.com/';
const smoke = process.argv.includes('--notch-browser-smoke');
if(smoke) app.setPath('userData', fs.mkdtempSync(path.join(app.getPath('temp'), 'notch-browser-smoke-')));
const stateFile = path.join(app.getPath('userData'), 'tabs.json');
const parent = Number(process.argv.find(s => s.startsWith('--notch-parent='))?.split('=')[1]);
let win, current, tabs = [], serial = 0, quitting = false;
const chromeHeight = 83;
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
  try { fs.mkdirSync(path.dirname(stateFile), {recursive:true}); fs.writeFileSync(stateFile, JSON.stringify({urls:tabs.map(t=>httpURL(t.view.webContents.getURL()) || t.url || home), index:tabs.indexOf(current)}), {mode:0o600}); } catch {}
}
function notify() {
  if (!win || win.isDestroyed()) return;
  win.webContents.send('browser:state', {tabs: tabs.map(t=>({id:t.id,title:t.view.webContents.getTitle()||'Новая вкладка'})), active:current?.id, url:current?.view.webContents.getURL()||current?.url||'', back:current?.view.webContents.navigationHistory.canGoBack(), forward:current?.view.webContents.navigationHistory.canGoForward()});
}
function layout() {
  if (!win || !current) return;
  const [width,height] = win.getContentSize();
  current.view.setBounds({x:0,y:chromeHeight,width,height:Math.max(1,height-chromeHeight)});
}
function select(t) {
  if (!t || !win) return;
  if (current) win.contentView.removeChildView(current.view);
  current=t; win.contentView.addChildView(t.view); layout(); notify(); save();
}
function create(url=home, activate=true) {
  if(tabs.length >= 30) return;
  const target=httpURL(url)||home;
  const view=new WebContentsView({webPreferences:{partition,sandbox:true,contextIsolation:true,nodeIntegration:false,webSecurity:true,webviewTag:false}});
  const t={id:++serial,view,url:target}; tabs.push(t);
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
function closeTab(t) {
  if(!t)return;
  const i=tabs.indexOf(t);
  if(current===t){win.contentView.removeChildView(t.view);current=null;}
  tabs.splice(i,1); t.view.webContents.close();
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
  win.on('close',e=>{if(!quitting){e.preventDefault();save();win.hide();}});
  win.on('closed',()=>{for(const t of tabs)t.view.webContents.close();tabs=[];current=null;win=null;});
  win.webContents.on('did-finish-load',notify);
  const ses=session.fromPartition(partition);
  ses.setPermissionRequestHandler((_wc,_permission,callback)=>callback(false));
  ses.setPermissionCheckHandler(()=>false);
  ses.on('will-download',(event,item)=>{
    event.preventDefault();
    if(win)dialog.showMessageBox(win,{type:'info',message:'Загрузки файлов пока не поддерживаются в Notch Browser.'});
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
    case 'state':notify();break;
    case 'new':create();break;
    case 'select':select(tabs.find(t=>t.id===value));break;
    case 'close':closeTab(tabs.find(t=>t.id===value));break;
    case 'go':{const u=address(value);if(u&&wc)wc.loadURL(u).catch(()=>{});break;}
    case 'back':if(wc?.navigationHistory.canGoBack())wc.navigationHistory.goBack();break;
    case 'forward':if(wc?.navigationHistory.canGoForward())wc.navigationHistory.goForward();break;
    case 'reload':wc?.reload();break;
  }
});
if(!app.requestSingleInstanceLock()){app.quit();}else{
  app.on('second-instance',show);app.on('activate',show);
  app.on('before-quit',()=>{quitting=true;save();});
  app.whenReady().then(async()=>{
    if(!smoke){init();return;}
    const server=require('node:http').createServer((_req,res)=>{res.writeHead(200,{'Content-Type':'text/html'});res.end('<title>Notch Chromium Smoke</title><p>OK</p>');});
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    home='http://127.0.0.1:'+server.address().port+'/';
    init();
    const wc=current.view.webContents;
    function finish(code){
      console.log(code===0?'Notch browser smoke passed':'Notch browser smoke failed');
      server.close();app.exit(code);
    }
    const check=()=>{if(wc.getTitle()==='Notch Chromium Smoke'&&wc.getURL()===home){finish(0);}};
    wc.on('did-finish-load',check);
    check();
    setTimeout(()=>finish(1),20000).unref();
  }).catch(err=>{console.error(err);app.exit(1);});
  if(Number.isSafeInteger(parent)&&parent>1)setInterval(()=>{try{process.kill(parent,0);}catch{app.quit();}},3000).unref();
}
