// The disc programs under a real DFS, with and without a second processor. node disc.mjs [case ...]
import {OneRom} from './onerom.mjs'; import {bbc,R,out} from './machines.mjs';
const svc=(t)=>{const d=new Uint8Array(0x4000).fill(0xff);d.set([0,0,0,0x4c,0x20,0x80,0x82,0x10,1,...[...t].map(c=>c.charCodeAt(0)),0]);d.set([0,0x28,0x43,0x29,0],0x10);d[0x20]=0x60;return d;};
const ssd=R('BBC/onerom.ssd');
const K={ 'B-DFS':['B',14], 'BPlus':['BPlus',2], 'Master':['Master',6], 'Master-Tube':['Master',6,{tm:{tube:true}}], 'B-Tube':['B16',2,{tm:{tube:true}}] };
let bad=0; const chk=(n,c,x)=>{ if(!c)bad++; out((c?'ok   ':'FAIL ')+n+(c?'':'\n     '+JSON.stringify(x))); };
for(const [n,[k,b,o]] of Object.entries(K)){ if(process.argv[2]&&!process.argv.slice(2).includes(n))continue; try{
  const e=new OneRom('other',[{name:'A',type:11,data:svc('First')},{name:'B',type:11,data:svc('Second')}]);
  const m=await bbc(k,k==='B'?{[12+(b&3)]:{dev:e}}:{[b]:{dev:e}},o??{}); m.loadDiscData(ssd,'x.ssd'); await m.boot(); const sh=k==='B'?b&3:b;
  if(n==='B-Tube'){ // DFS, ADFS and a second processor: PAGE is above &1F00, a limitation given in the README
   for(const c of ['*ORSCAN','*ORSWITC '+b+' 1','*ORRECOV']){ const r=await m.cmd(c,20); chk(n+' '+c+' refused',r.startsWith('PAGE too high')&&e.clean&&e.served===0,r); } continue; }
  let r=await m.cmd('*ORSCAN',20); chk(n+' *ORSCAN',r.endsWith(`ORSCAN\n\nROM ID ${sh} proto 0.1.5\n 0 27128 A\n 1 27128 B\nStarted with image 0, now using 0`)&&e.clean,r);
  r=await m.cmd('*ORSCAN B '+b,20); chk(n+' *ORSCAN B ROM ID',r===`ORSCAN\n\nROM ID ${b} proto 0.1.5\nStarted with image 0, now using 0`&&e.clean,r);
  r=await m.cmd('*RUN ORSWITC '+b+' 1',20); chk(n+' *RUN ORSWITC',r==='Switched 1, press CTRL-BREAK'&&e.clean&&e.served===1,r);
  r=await m.cmd('*ORRECOV',20); chk(n+' *ORRECOV',r==='Recovered, press CTRL-BREAK'&&e.clean&&e.served===0,r);
  r=await m.cmd('*ORSWITC 7',20); chk(n+' *ORSWITC range',r.startsWith('Out of range'),r);
  r=await m.cmd('MODE 0'); r=await m.cmd('*ORSCAN B',20); chk(n+' mode 0',r.includes(`ROM ID ${sh} proto`),r);
  chk(n+' protocol',!e.errors.length,e.errors);
 }catch(e){chk(n,false,e.message);} }
out(bad?bad+' FAILED':'all passed');
