const {contextBridge,ipcRenderer}=require('electron');
contextBridge.exposeInMainWorld('browser',{
 command:(name,value)=>ipcRenderer.send('browser:command',name,value),
 onState:(callback)=>ipcRenderer.on('browser:state',(_event,state)=>callback(state)),
 onDownloads:(callback)=>ipcRenderer.on('browser:downloads',(_event,rows)=>callback(rows)),
 onDownloadsVisible:(callback)=>ipcRenderer.on('browser:downloads-visible',(_event,value)=>callback(value))
});
