import {OneRom} from './onerom.mjs'; import {bbc,Electron,R,out} from './machines.mjs';
const rom=R('BBC/onerom.rom'); const part=process.argv[2];
const svc=(t)=>{const d=new Uint8Array(0x4000).fill(0xff);d.set([0,0,0,0x4c,0x20,0x80,0x82,0x10,1,...[...t].map(c=>c.charCodeAt(0)),0]);d.set([0,0x28,0x43,0x29,0],0x10);d[0x20]=0x60;return d;};
const two=(a,b)=>{const d=new Uint8Array(0x8000);d.set(a);d.set(b,0x4000);return d;};
const mk=async(k,s,o)=>{const m=k==='Electron'?new Electron(s,o):await bbc(k,s,o);await m.boot();return m;};
let bad=0; const chk=(n,c,x)=>{ if(!c)bad++; out((c?'ok   ':'FAIL ')+n+(c?'':'\n     '+JSON.stringify(x))); };
const brk=async(k,m)=>{if(k==='Electron'){m.resetRegisters();await m.boot();}else{m.keyDown('ControlLeft');m.reset(false);await m.runFor(1e6);m.keyUp('ControlLeft');await m.boot();}};
const one=(n,t=11,o)=>new OneRom(n,t===11?[{name:'A',type:11,data:svc('First')},{name:'B',type:11,data:svc('Second')}]:[{name:'A32',type:12,data:two(svc('Lo1'),svc('Hi1'))},{name:'B32',type:12,data:two(svc('Lo2'),svc('Hi2'))}],o);
const cnt=(r)=>(r.match(/ROM ID \d+/g)??[]).join();
const P={
async wide(){ // 32K image in a 32K socket: both halves visible
 for(const [k,lo,rb] of [['BPlus',4,2],['Master',6,3],['Compact',0,2],['Electron',2,12]]){
  for(const served of [true,false]){ const d=one('w',12,{servedKnown:served}); d.images[0].data=two(svc('Lo1'),svc('Hi1'));
  const w=o=>({dev:d,a14:'id'}); const m=await mk(k,{[lo]:w(),[lo+1]:w(),[rb]:{dev:rom}}); const T=k==='Electron'?0x2a0:0x2a1; chk(k+' table before',m.rd(T+lo)===0x82&&m.rd(T+lo+1)===0x82,0); const n=`${k} 32K pair ${lo}/${lo+1} served ${served?'known':'unknown'}: `;
  const before=Buffer.from(d.rams[0].data); const whole=()=>{d.now=()=>1e15;d.tick();d.now=()=>m.elapsedCycles??m.cyc;return !d.active_&&before.equals(Buffer.from(d.rams[d.active].data));};
  let r=await m.cmd('*ORSCAN B'); chk(n+'scan',cnt(r)==='ROM ID '+lo&&whole(),r);
  for(const b of [lo,lo+1]){r=await m.cmd('*ORSCAN B '+b); chk(n+'scan '+b,cnt(r)==='ROM ID '+b&&whole(),r);}
  if(served){ r=await m.cmd('*ORSWITCH '+lo+' 1'); const t=[lo,lo+1].map(b=>m.rd((k==='Electron'?0x2a0:0x2a1)+b)); chk(n+'switch, both table entries cleared',r==='Switched 1, press CTRL-BREAK'&&d.clean&&!t[0]&&!t[1],r+t);
   r=await m.cmd('*ORRECOVER'); chk(n+'recover',r==='Recovered, press CTRL-BREAK'&&d.clean&&d.served===0,r);} }
 }},
async high(){ // 32K image in a 16K socket (pin 27 high)
 for(const [k,b,rb] of [['B',14,15],['BPlus',8,2],['Master',8,3],['Electron',12,14],['Electron',0,12]]){ const d=one('h',12); const s=k==='B'?{14:{dev:d},15:{dev:rom}}:{[b]:{dev:d},[rb]:{dev:rom}};
  const m=await mk(k,s); let r=await m.cmd('*ORSCAN B'); chk(`${k} 32K image in 16K socket ${b}: scan`,cnt(r)===`ROM ID ${k==='B'?2:b}`&&d.clean,r);
  r=await m.cmd('*ORSWITCH 1');chk(`${k} 32K image in 16K socket ${b}: switch`,r==='Switched 1, press CTRL-BREAK'&&d.clean,r);}},
async dup(){ // 16K image in a 32K socket shows twice; two devices
 for(const [k,lo,rb,b2] of [['BPlus',4,2,9],['Master',6,3,1],['Compact',0,2,3],['Electron',2,12,13]]){ const d=one('d'),e=one('e'); const m=await mk(k,{[lo]:{dev:d},[lo+1]:{dev:d},[rb]:{dev:rom},[b2]:{dev:e}});
  let r=await m.cmd('*ORSCAN B'); chk(`${k} two devices, one doubled`,cnt(r)===[lo,b2].sort((a,b)=>a-b).map(x=>'ROM ID '+x).join()&&d.clean&&e.clean,r);
  r=await m.cmd('*ORSWITCH 1'); chk(`${k} two devices need ROM ID`,r.startsWith('Need ROM ID'),r);
  r=await m.cmd('*ORSWITCH '+(lo+1)+' 1'); chk(`${k} switch by alias`,r.startsWith('Switched 1')&&d.served===1&&e.served===0&&d.clean&&e.clean,r); }},
async brk(){ // BREAK after a switch: the MOS picks up the new ROM; over the language it waits for it
 for(const [k,b,rb] of [['B',14,15],['BPlus',2,3],['Master',6,3],['Compact',2,3],['Electron',3,12]]){ const d=one('b'); const s=k==='B'?{14:{dev:d},15:{dev:rom}}:{[b]:{dev:d},[rb]:{dev:rom}}; const m=await mk(k,s);
  await m.cmd('*ORSWITCH 1'); await brk(k,m);
  const r=await m.cmd('*HELP'); const t=m.rd((k==='Electron'?0x2a0:0x2a1)+(k==='B'?14:b)); chk(`${k} new ROM found after BREAK, machine works`,t===0x82&&(k==='Master'||r.includes('OneROM 0.8.0')),r+t);}
 for(const k of ['B','BPlus','Master','Compact','Electron']){ const bas=k==='Electron'?R('/tmp/ref/ElectronFpga/roms/Basic2.rom'):R(/M|C/.test(k)?'/tmp/ref/b2/etc/roms/M128/3.20/basic4.rom':'/tmp/ref/jsbeeb/public/roms/BASIC.ROM');
  const alt=bas.slice(); alt[0x3ff0]^=1; const d=new OneRom('l',[{name:'BASIC',type:11,data:bas},{name:'BASIC2',type:11,data:alt}]);
  const b={B:12,BPlus:15,Master:12,Compact:14,Electron:10}[k], rb={B:14,BPlus:2,Master:3,Compact:2,Electron:12}[k];
  const m=await mk(k,k==='Electron'?{10:{dev:d},12:{dev:rom}}:{[b]:{dev:d},[rb]:{dev:rom}});
  const r=await m.cmd('*ORSWITCH '+b+' 1',12); await brk(k,m); const r2=await m.cmd('PRINT 6*7'); chk(`${k} switching the BASIC socket waits`,r.includes('waits until you press CTRL-BREAK\n<<HUNG')&&!/Acorn|BBC/.test(r)&&d.clean&&d.served===1&&r2==='42',[r,r2,d.served,d.clean]); }},
async mos(){ // other MOS versions
 const B='/tmp/ref/b2/etc/roms/';
 for(const [n,k,dir,ids] of [['Master 3.50','Master',B+'M128/3.50/',{15:'terminal',14:'view',13:'adfs',12:'basic4',11:'edit',10:'viewsht',9:'dfs'}],['Compact 5.00','Compact',B+'MCompact/5.00/',{15:'utils',14:'basic4',13:'adfs'}],['Compact 5.11i','Compact',B+'MCompact/5.11i/',{15:'utils',14:'basic4',13:'adfs',12:'international',11:'arabic'}]]){
  const d=new OneRom('o',[{name:'ONEROM',type:11,data:rom},{name:'B',type:11,data:svc('Second')}]); let m;
  try{ m=await bbc(k,{2:{dev:d}},{mos:dir+'mos.rom',ids:Object.fromEntries(Object.entries(ids).map(([b,f])=>[b,dir+f+'.rom']))}); m._idleAddress=undefined; const {findIdleAddress}=await import('/tmp/ref/jsbeeb/src/models.js'); m._idleAddress=findIdleAddress(m.processor.ramRomOs.subarray(m.processor.osOffset,m.processor.osOffset+0x4000)); await m.boot();
  let r=await m.cmd('*ORSCAN'); chk(n+' scan',r.includes('ROM ID 2 proto')&&d.clean,r); r=await m.cmd('*ORSWITCH 1'); chk(n+' own switch',r.endsWith('Switched 1, press CTRL-BREAK')&&d.clean,r); r=await m.cmd('PRINT 6*7');chk(n+' alive',r==='42',r);}catch(e){chk(n,false,e.message);} }},
async elkdisc(){ // disc programs on the Electron, filing system replaced by OSARGS model
 const dfs=R('BBC/onerom.ssd'); const f={}; for(let i=0;i<dfs[0x105]/8;i++){const n=String.fromCharCode(...dfs.slice(8+8*i,15+8*i)).trim(),e=dfs.slice(0x108+8*i,0x110+8*i);const st=(e[7]|(e[6]&3)<<8)*256;f[n]={load:e[0]|e[1]<<8,exec:e[2]|e[3]<<8,data:dfs.slice(st,st+(e[4]|e[5]<<8))};}
 for(const mode of [6,0]) for(const [n,args,exp] of [['ORSCAN','B','ORSCAN\n\nROM ID 3 proto 0.1.5\nStarted with image 0, now using 0'],['ORSWITC','3 1','Switched 1, press CTRL-BREAK'],['ORRECOV','','Recovered, press CTRL-BREAK']]){
  const d=one('x'); if(n==='ORRECOV'){d.load([0,1]);} const m=await mk('Electron',{3:{dev:d}}); if(mode!==6)await m.cmd('MODE '+mode);
  m.ram.set(f[n].data,f[n].load); [...args+'\r'].forEach((c,i)=>m.ram[0x900+i]=c.charCodeAt(0));
  m.fs=c=>{if(c.pc===c.vec(0x214)&&c.a===1&&c.y===0){c.ram.set([0,9,0xff,0xff],c.x);c.rts();return true;}};
  let r=await m.cmd('CALL &'+f[n].exec.toString(16).toUpperCase()); chk(`Electron mode ${mode} disc ${n}`,r===exp&&d.clean&&!m.badWrites.length,r); r=await m.cmd('PRINT 6*7');chk(`Electron mode ${mode} after ${n}`,r==='42',r);} },
};
try{await P[part]();}catch(e){chk(part,false,e.stack);} out(bad?bad+' FAILED':'all passed');
