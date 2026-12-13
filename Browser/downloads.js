'use strict';
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');

const {typeFor}=require('./media-viewer');

function createDownloads({app,shell,session,smoke,send,started,openMedia}){
  const history=path.join(app.getPath('userData'),'downloads.json');
  const records=new Map();
  const live=new Map();
  const samples=new Map();
  const api={publish,persist,action,onComplete:null};
  try{
    const rows=JSON.parse(fs.readFileSync(history,'utf8'));
    if(Array.isArray(rows))for(const r of rows.slice(0,200)){
      if(!r||typeof r.id!=='string'||typeof r.name!=='string')continue;
      records.set(r.id,{...r,status:['completed','cancelled','failed'].includes(r.status)?r.status:'failed',speed:0,canResume:false});
    }
  }catch{}
  function publish(){
    send([...records.values()].sort((a,b)=>b.created-a.created).map(({path:localPath,...r})=>({...r,canPreview:r.status==='completed'&&typeof localPath==='string'&&!!typeFor(localPath)})));
  }
  function persist(){
    try{
      fs.mkdirSync(path.dirname(history),{recursive:true});
      const rows=[...records.values()].sort((a,b)=>b.created-a.created).slice(0,200);
      const tmp=history+'.tmp';
      fs.writeFileSync(tmp,JSON.stringify(rows),{mode:0o600});
      fs.renameSync(tmp,history);
    }catch(error){console.error('Download history:',error.message);}
  }
  session.on('will-download',(_event,item)=>{
    const filename=path.basename(item.getFilename()||'download').replace(/[\x00-\x1f]/g,'_');
    const id=crypto.randomUUID();
    const r={id,name:filename==='.'||filename==='..'?'download':filename,path:'',created:Date.now(),status:'progressing',received:0,total:item.getTotalBytes(),speed:0,canResume:false};
    if(smoke)item.setSavePath(path.join(app.getPath('userData'),'smoke-download.txt'));
    else item.setSaveDialogOptions({title:'Сохранить файл',defaultPath:path.join(app.getPath('downloads'),r.name)});
    records.set(id,r);live.set(id,item);samples.set(id,{time:Date.now(),bytes:0});started();publish();
    item.on('updated',(_event,state)=>{
      const now=Date.now(), bytes=item.getReceivedBytes(), prev=samples.get(id);
      r.received=bytes;r.total=item.getTotalBytes();r.status=item.isPaused()?'paused':state;
      r.canResume=item.canResume();
      if(r.status!=='progressing')r.speed=0;
      else if(now-prev.time>=300){r.speed=Math.max(0,(bytes-prev.bytes)*1000/(now-prev.time));samples.set(id,{time:now,bytes});}
      r.path=item.getSavePath()||'';
      if(r.path)r.name=path.basename(r.path);
      publish();
    });
    item.once('done',(_event,state)=>{
      r.status=state==='completed'?'completed':state==='cancelled'?'cancelled':'failed';
      r.received=item.getReceivedBytes();r.total=item.getTotalBytes();r.path=item.getSavePath()||'';
      if(r.path)r.name=path.basename(r.path);
      r.speed=0;r.canResume=false;live.delete(id);samples.delete(id);
      persist();publish();api.onComplete?.(r);
    });
  });
  function action(id,command){
    if(typeof id!=='string'||typeof command!=='string')return;
    const r=records.get(id),item=live.get(id);
    if(!r)return;
    if(item){
      if(command==='pause'&&r.status==='progressing'){item.pause();r.status='paused';r.speed=0;r.canResume=item.canResume();}
      else if(command==='resume'&&(r.status==='paused'||r.status==='interrupted')&&item.canResume()){
        samples.set(id,{time:Date.now(),bytes:item.getReceivedBytes()});item.resume();r.status='progressing';r.speed=0;
      }else if(command==='cancel'){item.cancel();return;}
      publish();
    }else if(command==='preview'&&r.status==='completed'&&typeof r.path==='string'&&path.isAbsolute(r.path)&&typeFor(r.path)){
      openMedia(r.path);
    }else if(command==='reveal'&&r.status==='completed'&&path.isAbsolute(r.path)&&fs.existsSync(r.path)){
      shell.showItemInFolder(r.path);
    }else if(command==='forget'){
      records.delete(id);persist();publish();
    }
  }
  return api;
}
module.exports={createDownloads};
