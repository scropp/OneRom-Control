// The ROM's commands leave the user's memory alone: program, variables, free memory and &70-&8F, also after
// errors. node memory.mjs <B|BPlus|Master|Compact> [own]     (own: the control ROM is the One ROM's image)
import {OneRom} from './onerom.mjs'; import {bbc,R,out} from './machines.mjs';
const rom=R('BBC/onerom.rom');
const svc=(t)=>{const d=new Uint8Array(0x4000).fill(0xff);d.set([0,0,0,0x4c,0x20,0x80,0x82,0x10,1,...[...t].map(c=>c.charCodeAt(0)),0]);d.set([0,0x28,0x43,0x29,0],0x10);d[0x20]=0x60;return d;};
let bad=0; const chk=(n,c,x)=>{ if(!c)bad++; out((c?'ok   ':'FAIL ')+n+(c?'':'\n     '+JSON.stringify(x))); };
const [k,how]=process.argv.slice(2), own=how==='own';
const [b,rb]={B:[14,15],BPlus:[2,3],Master:[6,3],Compact:[2,1]}[k];
const e=new OneRom('o',[{name:'A',type:11,data:own?rom:svc('First')},{name:'B',type:11,data:svc('Second')},{name:'C',type:11,data:own?rom:svc('Third')}]);
const at=(x,d)=>k==='B'?{[12+(x&3)]:{dev:d}}:{[x]:{dev:d}};
const m=await bbc(k,own?at(b,e):{...at(b,e),...at(rb,rom)}); await m.boot(); let r;
for(const mode of [7,0]){
  await m.cmd('MODE '+mode); await m.cmd('NEW'); await m.cmd('10 PRINT A$;Z%'); const page=parseInt(await m.cmd('PRINT ~PAGE'),16), high=parseInt(await m.cmd('PRINT ~HIMEM'),16);
  await m.cmd('A$="KEEP":Z%=1234'); const lo=page, hi=high-0x300, top=page+0x200;
  const w=a=>(a*7+(a>>8)*31)&255; for(let a=top;a<hi;a++)m.processor.writemem(a,w(a)); for(let a=0x70;a<0x90;a++)m.processor.writemem(a,a^0x55);
  const snap=()=>{const r=[];for(let a=lo;a<hi;a++)r.push(m.rd(a));for(let a=0x70;a<0x90;a++)r.push(m.rd(a));return r;}; const was=snap();
  const same=(n,ok,r)=>{ const now=snap(), d=now.map((v,i)=>v!==was[i]?i:-1).filter(i=>i>=0); chk(`${k}${own?' own':''} MODE ${mode}: ${n}`,ok&&!d.length&&e.clean,[r,d.length,d.slice(0,4).map(i=>(i<hi-lo?i+lo:i-(hi-lo)+0x70).toString(16)),e.clean,e.served]); };
  const go=async(line,want)=>{ const r=await m.cmd(line,20); same(line,r.includes(want),r); };
  await go('*ORSCAN','27128 C'); await go('*ORSCAN B '+b,'proto'); await go(`*ORSWITCH ${b} 0`,'Already 0'); await go('*ORRECOVER','Recovered');
  if(!own){ await go(`*ORSWITCH ${b} 1`,'Switched 1'); await go('*ORRECOVER '+b,'Recovered'); }
  await go(`*ORSWITCH ${b} 9`,'Out of range'); await go('*ORSWITCH X','Syntax'); await go('*ORSCAN 16','Syntax');
  r=await m.cmd('RUN'); chk(`${k} MODE ${mode}: program runs`,r.includes('0'),r);
  m.processor.writemem(0x70,0); r=await m.cmd('PRINT 6*7'); chk('  alive',r.endsWith('42'),r);
}
r=await m.cmd(`*ORSWITCH ${b} 2`,20); chk('switch',r.endsWith('press CTRL-BREAK')&&e.clean&&e.served===2,r);
m.keyDown('ControlLeft');m.reset(false);await m.runFor(1e6);m.keyUp('ControlLeft');await m.boot(); await m.cmd('OLD'); r=await m.cmd('LIST'); chk('program there after CTRL-BREAK and OLD',/10 *PRINT/.test(r),r);
chk('protocol',!e.errors.length,e.errors); out(bad?bad+' FAILED':'all passed');
