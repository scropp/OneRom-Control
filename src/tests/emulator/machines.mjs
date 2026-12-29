import {readFileSync} from 'node:fs';
import {TestMachine} from '/tmp/ref/jsbeeb/src/test-machine.js';
import {Cpu6502} from '/tmp/ref/jsbeeb/src/6502.js';
import {findModel} from '/tmp/ref/jsbeeb/src/models.js';
const Base=Object.getPrototypeOf(Cpu6502);
// a full path, or a file in the release folder
export const R=p=>new Uint8Array(readFileSync(p[0]==='/'?p:new URL('../../../release/'+p,import.meta.url)));
export const out=(...a)=>process.stdout.write(a.join(' ')+'\n');
// sockets: ROM ID -> {dev, a14:'high'|'id'}
function hook(cpu, sockets, pagedId, extra){
  const orig=cpu.readmem.bind(cpu);
  cpu.readmem=function(a){
    a&=0xffff;
    if(a>=0x8000&&a<0xc000){
      const b=pagedId(a); const s=b==null?null:sockets[b];
      if(s) { if(s.dev instanceof Uint8Array) return s.dev[a&0x3fff]; return s.dev.read((a&0x3fff)|((s.a14==='id'?b&1:1)<<14)); }
    }
    return extra?extra(a,orig):orig(a);
  };
}
const MODEL={B:'B-stock',B16:'B1770',Master:'Master',MasterADFS:'MasterADFS',Compact:'MasterCompact'};
export async function bbc(kind, sockets={}, opts={}){
  const m=new TestMachine(kind==='BPlus'?'B1770':MODEL[kind], opts.tm??{});
  await m.initialise();
  const cpu=m.processor;
  let andy=null;
  if(kind==='BPlus'){ // B+ MOS 2.0, paged RAM on FE30 bit 7; 16 ids
    cpu.ramRomOs.set(R('/tmp/ref/b2/etc/roms/B+MOS.rom').slice(-0x4000),cpu.osOffset);
    andy=new Uint8Array(0x3000);
  }
  if(kind==='BPlus')m._idleAddress=0xdf70;
  if(opts.mos) cpu.ramRomOs.set(R(opts.mos),cpu.osOffset);
  for(const [b,p] of Object.entries(opts.ids??{})) cpu.romBank(+b).set(typeof p==='string'?R(p):p);
  hook(cpu,sockets,a=>{ if(cpu.model.isMaster&&(cpu.romsel&0x80)&&a<0x9000)return null; if(andy&&(cpu.romsel&0x80)&&a<0xb000)return null; return cpu.pagedBank;},
    andy?(a,o)=>(cpu.romsel&0x80&&a>=0x8000&&a<0xb000)?andy[a-0x8000]:o(a):null);
  if(andy){const w=cpu.writemem.bind(cpu);cpu.writemem=(a,v)=>{a&=0xffff;if(cpu.romsel&0x80&&a>=0x8000&&a<0xb000)andy[a-0x8000]=v;else w(a,v);};}
  for(const s of Object.values(sockets)) if(s.dev.read) s.dev.now=()=>m.elapsedCycles;
  cpu.reset(true);
  m.startCapture(); m.kind=kind;
  m.cmd=async(line,secs=6)=>{ m.drainText({raw:true}); await m.type(line); const t0=m.elapsedCycles;
     try{await m.runUntilInput(secs);}catch(e){return m.drainText({raw:true}).trim()+'\n<<HUNG pc='+cpu.pc.toString(16)+' '+e.message+'>>';} m.took=(m.elapsedCycles-t0)/2e6;
     return m.drainText({raw:true}).split('\n').slice(1).join('\n').replace(/\n?>\s*$/,'').trim(); };
  m.boot=async()=>{ await m.runUntilInput(10); return m.drainText({raw:true}); };
  m.rd=a=>cpu.peekmem(a);
  return m;
}
export class Electron extends Base {
  constructor(sockets={},{os='/tmp/ref/ElectronFpga/roms/os100.rom',basic='/tmp/ref/ElectronFpga/roms/Basic2.rom'}={}){
    super(findModel('B-stock'),{cycleAccurate:false});
    this.kind='Electron'; this.ram=new Uint8Array(0x8000); this.os=R(os); this.basic=R(basic); this.sockets=sockets;
    this.sel=0;
    this.cyc=0; this.ist=0x82; this.ien=0; this.text=''; this.keys=[]; this.badWrites=[];
    for(const s of Object.values(sockets)) if(s.dev.read) s.dev.now=()=>this.cyc;
    this.nextFrame=39936; this.half=0; this.resetRegisters(); this.s=0xff; this.takeInt=false;
  }
  polltime(c){this.cyc+=c; if(this.cyc>=this.nextFrame){this.nextFrame+=19968;this.half^=1;this.ist|=this.half?4:8;} this.upd();}
  polltimeAddr(c){this.polltime(c);}
  upd(){this.interrupt=(this.ist&this.ien&0x7c)?1:0;}
  readmem(a){
    a&=0xffff;
    if(a<0x8000)return this.ram[a];
    if(a<0xc000){
      const b=this.sel;
      if(b===8||b===9){return 0;}  // keyboard: no key down
      if(b===10||b===11){const s=this.sockets[10]; if(s)return s.dev.read((a&0x3fff)|0x4000); return this.basic[a&0x3fff];}
      const s=this.sockets[b]; if(!s)return (a>>8);
      if(s.dev instanceof Uint8Array)return s.dev[a&0x3fff];
      return s.dev.read((a&0x3fff)|((s.a14==='id'?b&1:1)<<14));
    }
    if(a>=0xfc00&&a<0xfe00)return 0xff;
    if((a&0xff00)===0xfe00){ if((a&15)===0){const v=this.ist|((this.ist&this.ien&0x7c)?1:0)|0x80;this.ist&=~2;return v;} if((a&15)===4)return 0; return 0xff; }
    return this.os[a&0x3fff];
  }
  writemem(a,v){
    a&=0xffff;
    if(a<0x8000){this.ram[a]=v;return;}
    if((a&0xff00)===0xfe00){
      if(a>=0xfe10)this.badWrites.push(a.toString(16)+'='+v.toString(16));
      const r=a&15;
      if(r===0){this.ien=v;}
      if(r===5){ if(v&0x10)this.ist&=~4; if(v&0x20)this.ist&=~8; if(v&0x40)this.ist&=~0x40;
        const n=v&15; if(!(v&0xf0)||n){ const internal=this.sel>=8&&this.sel<=11;
          if(n>=8||!internal) this.sel=n; /* 0-7 ignored while an internal page is selected */ } }
      this.upd();
    }
  }
  vec(a){return this.ram[a]|this.ram[a+1]<<8;}
  rts(){const l=this.pull(),h=this.pull();this.pc=((h<<8|l)+1)&0xffff;}
  step(){
    if(this.pc===this.vec(0x20e))this.text+=this.a===10?'\n':this.a>=32&&this.a<127?String.fromCharCode(this.a):'';
    if(this.pc===this.vec(0x210)){ if(!this.keys.length)return false; this.a=this.keys.shift(); this.p.c=false; this.rts(); return true; }
    if(this.fs&&this.fs(this))return true;
    const op=this.readmem(this.pc); this.incpc(); this.runner.run(op); if(this.takeInt)this.brk(true);
    return true;
  }
  run(max){const end=this.cyc+max; while(this.cyc<end)if(!this.step())return true; return false;}
  async boot(){const ok=this.run(20e6);const t=this.text;this.text='';return ok?t:t+'<<HUNG '+this.pc.toString(16)+'>>';}
  async cmd(line,secs=8){this.text='';this.keys=[...line].map(c=>c.charCodeAt(0)).concat(13);const t=this.cyc;const ok=this.run(secs*2e6);this.took=(this.cyc-t)/2e6;
    let r=this.text.split('\n').slice(1).join('\n').replace(/\n?>\s*$/,'').trim(); return ok?r:r+'\n<<HUNG pc='+this.pc.toString(16)+' id='+this.sel+'>>';}
  rd(a){return this.readmem(a);}
}
