// How long each command takes, in seconds of the BBC's time. node speed.mjs [onerom.rom]
import {OneRom} from './onerom.mjs'; import {bbc,Electron,R,out} from './machines.mjs';
const rom=R(process.argv[2]??'BBC/onerom.rom');
const svc=(t)=>{const d=new Uint8Array(0x4000).fill(0xff);d.set([0,0,0,0x4c,0x20,0x80,0x82,0x10,1,...[...t].map(c=>c.charCodeAt(0)),0]);d.set([0,0x28,0x43,0x29,0],0x10);d[0x20]=0x60;return d;};
for(const k of ['B','Master','Electron']){ const mk=()=>new OneRom('o',[{name:'A',type:11,data:svc('First')},{name:'B',type:11,data:svc('Second')},{name:'C',type:11,data:svc('C')}]);
  for(const two of [false,true]){ const a=mk(),b=mk(); const id=k==='B'?2:k==='Master'?6:2, s=k==='B'?{14:{dev:a},...(two?{13:{dev:b}}:{}),15:{dev:rom}}:{[id]:{dev:a},...(two?{7:{dev:b}}:{}),3:{dev:rom}};
    const m=k==='Electron'?new Electron(s):await bbc(k,s); await m.boot(); const t=[];
    for(const c of ['*ORSCAN','*ORSCAN B','*ORSCAN '+id,'*ORSWITCH '+id+' 1','*ORRECOVER '+id]){ const r=await m.cmd(c,20); t.push(c.slice(3)+' '+m.took.toFixed(2)+(/need|no one|bad/i.test(r)?'!':'')); }
    out(`${k} with ${two?'two':'one'}: ${t.join(', ')}`); } }
