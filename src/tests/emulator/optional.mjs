// Two One ROMs: *ORSCAN lists both, and the commands that change one need its ROM ID. node optional.mjs <machine> [disc]
import {OneRom} from './onerom.mjs'; import {bbc,Electron,R,out} from './machines.mjs';
const [k,how]=process.argv.slice(2), disc=how==='disc', elk=k==='Electron';
const rom=R('BBC/onerom.rom'), ssd=R('BBC/onerom.ssd');
let bad=0; const chk=(n,c,x)=>{ if(!c)bad++; out((c?'ok   ':'FAIL ')+`${k} ${how??''}: ${n}`+(c?'':'\n     '+JSON.stringify(x))); };
const svc=t=>{const d=new Uint8Array(0x4000).fill(0xff);d.set([0,0,0,0x4c,0x20,0x80,0x82,0x10,1,...Buffer.from(t),0]);d.set([0,0x28,0x43,0x29,0],0x10);d[0x20]=0x60;return d;};
const mk=()=>new OneRom('o',[{name:'A',type:11,data:svc('One')},{name:'B',type:11,data:svc('Two')}],{});
// lo and hi: the ROM IDs shown; at: where they are fitted; rb: the control ROM
const [lo,hi,at,rb]={Bdisc:[2,3,[14,15]],B:[1,2,[13,14],15],BPlus:[2,9,[2,9],3],Master:[3,6,[3,6],7],Compact:[1,2,[1,2],3],Electron:[2,7,[2,7],12]}[k==="B"&&disc?"Bdisc":k];
const a=mk(), b=mk(), s={[at[0]]:{dev:a},[at[1]]:{dev:b},...(disc?{}:{[rb]:{dev:rom}})};
const m=elk?new Electron(s):await bbc(k,s); if(disc)m.loadDiscData(ssd,'x.ssd');
await m.boot();
const ids=r=>(r.match(/ROM ID +\d+/g)??[]).map(x=>+x.slice(6)).join(), clean=()=>a.clean&&b.clean;
let r=await m.cmd('*ORSCAN',20); chk('ORSCAN lists both',ids(r)===`${lo},${hi}`&&clean(),r);
r=await m.cmd(`*ORSCAN ${hi}`,20); chk('ORSCAN of one',ids(r)===`${hi}`&&clean(),r);
const [sw,re]=disc?['ORSWITC','ORRECOV']:['ORSWITCH','ORRECOVER'];
for(const c of [sw+' 1',re]){r=await m.cmd('*'+c,20); chk(c+' needs it',r.startsWith('Need ROM ID')&&clean(),r);}
r=await m.cmd(`*${sw} ${hi} 1`,20); chk(sw+' of one',r==='Switched 1, press CTRL-BREAK'&&a.served===0&&b.served===1&&clean(),r);
r=await m.cmd(`*${re} ${hi}`,20); chk(re+' of one',r==='Recovered, press CTRL-BREAK'&&b.served===0&&clean(),r);
out(bad?bad+' FAILED':'all passed');
