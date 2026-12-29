import {OneRom} from './onerom.mjs'; import {bbc,Electron,R,out} from './machines.mjs';
const rom=R('BBC/onerom.rom');
const svc=(t)=>{const d=new Uint8Array(0x4000).fill(0xff);d.set([0,0,0,0x4c,0x20,0x80,0x82,0x10,1,...[...t].map(c=>c.charCodeAt(0)),0]);d.set([0,0x28,0x43,0x29,0],0x10);d[0x20]=0x60;return d;};
const two=(a,b)=>{const d=new Uint8Array(0x8000);d.set(a);d.set(b,0x4000);return d;};
const only=process.argv[2];
export async function mk(k,s,o){return k==='Electron'?new Electron(s,o):await bbc(k,s,o);}
let bad=0; const chk=(n,c,x)=>{ if(!c)bad++; out((c?'ok   ':'FAIL ')+n+(c?'':'\n     '+JSON.stringify(x))); };
const mod4=(d,b)=>({[12+(b&3)]:{dev:d}});
// [label, machine, sockets(dev), own ROM ID, target ROM ID, expected scan ROM ID]
const cases=[];
const place=(k,b,d)=>k==='B'?mod4(d,b):{[b]:{dev:d}};
for(const [k,ids] of Object.entries({B:[14,13],BPlus:[2,7,9,13],Master:[0,3,6,7,8],MasterADFS:[5],Compact:[1,2,7],Electron:[0,3,7,12,13,15]})) for(const b of ids) cases.push([k,b]);
for(const [k,b] of cases){ if(only&&only!==k)continue;
  // 1. One ROM holds the control ROM itself
  const d=new OneRom('own',[{name:'ONEROM',type:11,data:rom},{name:'VIEW',type:11,data:svc('Second')},{name:'WIDE',type:12,data:two(svc('A'),svc('B'))}]);
  const shown=k==='B'?b&3:b; const n=`${k} own ${b}: `;
  let m; try{ m=await mk(k,place(k,b,d)); await m.boot(); }catch(e){chk(n+'boot',false,e.message);continue;}
  let r=await m.cmd('*ORSCAN'); chk(n+`scan (${m.took.toFixed(1)}s)`, r===`ORSCAN\n\nROM ID ${shown} proto 0.1.5\n 0 27128 ONEROM\n 1 27128 VIEW\n 2 27256 WIDE\nStarted with image 0, now using 0`&&d.clean, r+' '+d.clean);
  r=await m.cmd('*ORSCAN B '+b); chk(n+'scan ROM ID', r.includes(`ROM ID ${b} proto`)&&d.clean,r);
  r=await m.cmd('*ORSWITCH 2'); chk(n+'incompatible',r.startsWith('Incompatible')&&d.clean,r);
  r=await m.cmd('*ORSWITCH 1'); chk(n+'switch own',r==='Leaving command image\nSwitched 1, press CTRL-BREAK'&&d.clean&&d.served===1,r+d.served);
  r=await m.cmd('PRINT 6*7'); chk(n+'alive after',r==='42',r);
  chk(n+'no protocol errors',!d.errors.length&&!(m.badWrites?.length),d.errors.join()+m.badWrites);
  // 2. control ROM in a plain chip, One ROM elsewhere
  const rb=k==='B'?15:k==='Electron'?(b===12?14:12):k==='Compact'?3:k==='BPlus'?(b===9?8:9):k.startsWith('Master')?(b===3?2:3):0;
  if((k==='BPlus'&&b===9)||rb===b)continue;
  const e=new OneRom('other',[{name:'A',type:11,data:svc('First')},{name:'B',type:11,data:svc('Second')}]);
  m=await mk(k,{...place(k,b,e),[rb]:{dev:rom}}); await m.boot(); const p=`${k} other ${b}: `;
  r=await m.cmd('*ORSWITCH '+b+' 1'); chk(p+'switch',r==='Switched 1, press CTRL-BREAK'&&e.clean&&e.served===1,r);
  r=await m.cmd('*ORSWITCH 1'); chk(p+'already',r==='Already 1'&&e.clean,r);
  r=await m.cmd('*ORRECOVER'); chk(p+'recover',r==='Recovered, press CTRL-BREAK'&&e.clean&&e.served===0,r);
  r=await m.cmd('PRINT 6*7'); chk(p+'alive',r==='42',r);
}
out(bad?bad+' FAILED':'all passed');
