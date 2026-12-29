// Bus-level model of a One ROM running host-control 0.1.8 (RBCP 0.1.5).
const KNOCK=[0x21,0x52,0x42,0x43,0x50,0x21];
const SIZE={0x0B:0x4000,0x0C:0x8000};
export class OneRom {
  constructor(name, images, {boot=0, proto=[0,1,5], rams=8, now=()=>0, servedKnown=true}={}) {
    Object.assign(this,{name,images,boot,proto,now,servedKnown});
    this.rams=Array.from({length:rams},()=>null);
    this.active=0; this.loaded=[0,boot]; this.served=boot;
    this.rams[0]=this.copy(boot); this.reset(); this.log=[]; this.busyUntil=0; this.pend=null; this.errors=[];
  }
  copy(i){const im=this.images[i];return {type:im.type,data:Uint8Array.from(im.data)};}
  get size(){return SIZE[this.rams[this.active].type];}
  reset(){this.active_=false;this.k=0;this.buf=null;this.pend=null;this.busyUntil=0;}
  tick(){ if(this.pend&&this.now()>=this.busyUntil){const f=this.pend;this.pend=null;f();} }
  read(addr){ // addr = address lines seen at the chip
    this.tick();
    const r=this.rams[this.active]; const v=r.data[addr&(this.size-1)];
    this.cap(addr&(this.size-1)); return v;
  }
  peek(addr){this.tick();const r=this.rams[this.active];return r.data[addr&(this.size-1)];}
  cap(addr){
    if(this.pend) return;                       // ring is reset at completion
    const b=addr&255;
    if(this.active_){ if((addr>>8)!==this.cfg.page) return; }
    else if(!this.buf){                          // hunting for the knock
      if(b===KNOCK[this.k]){this.k++; if(this.k===6){this.k=0;this.buf=[];}}
      else this.k=(b===KNOCK[0])?1:0;
      return;
    }
    (this.buf??=[]).push(b);
    this.parse();
  }
  static nargs(g,c){const t={0:[0,9,0,0,1,2,9,9],1:[0,1,0,0,0,0,0,5,0,0],2:[5,1,2,5]};return t[g]?.[c]??0;}
  parse(){
    const [g,c,...a]=this.buf; if(c===undefined) return;
    if(g===0xAA&&c===0xAA){this.log.push('RESET');this.reset();return;}
    if(a.length<OneRom.nargs(g,c)) return;
    this.buf=null; this.exec(g,c,a);
  }
  h(o,v){this.rams[this.active].data[this.cfg.off+o]=v;}
  exec(g,c,a){
    const key=g+'.'+c;
    if(!this.active_){
      if(key==='0.1'){
        const page=a[0]|a[1]<<8, off=a[2]|a[3]<<8|a[4]<<16, sz=a[5]|a[6]<<8;
        if((page<<8)>=this.size||off+8>this.size||off&3||a[7]===0xAA||a[8]===0xAA){this.log.push('ENTER-DISCARD');return;}
        this.cfg={page,off,sz,comp:a[7],ok:a[8]};
        const d=this.rams[this.active].data; this.tok=d[off+2]|d[off+3]<<8;
        if(off+sz>this.size*2){this.log.push('ENTER-REFUSED');this.begin(g,c);this.finish(()=>false,40);return;}
        this.log.push('ENTER p'+page.toString(16)); this.active_=true;
        this.begin(g,c); this.finish(()=>true,40); return;
      }
      this.errors.push('cmd-mode '+key); return;
    }
    if(key==='0.5'){this.log.push(`LOADEXIT ${a}`);this.pendx(()=>{this.load(a);this.active_=false;},6000);return;}
    if(key==='0.3'){this.log.push('EXIT');this.active_=false;return;}
    if(key==='0.4'){this.log.push('SWEXIT '+a);this.sw(a[0]);this.active_=false;return;}
    if(key==='0.6'){this.log.push('RESTORE '+a[8]);for(let i=0;i<a[8]&&a[8]<=8;i++)this.h(i,a[i]);this.active_=false;return;}
    this.log.push(key+(a.length?' '+a:''));
    const D=(o,b)=>b.forEach((v,i)=>{if(o+i<this.cfg.sz-8)this.h(8+o+i,v);});
    const rec=i=>{const im=this.images[i];const r=new Array(32).fill(0);r[0]=im.type;[...im.name].slice(0,30).forEach((ch,j)=>r[1+j]=ch.charCodeAt(0));return r;};
    this.begin(g,c);
    const sv=this.servedKnown?this.served:0xFF;
    const f={
      '0.0':()=>true,
      '0.2':()=>{this.exitAfter=true;return true;},
      '1.0':()=>(D(0,[this.images.length]),true),
      '1.1':()=>a[0]<this.images.length&&(D(0,rec(a[0])),true),
      '1.2':()=>{const n=this.images.length,sp=this.cfg.sz-12,w=Math.min(n,sp>>5);D(0,[n,w,w<n?1:0,0]);for(let i=0;i<w;i++)D(4+32*i,rec(i));return true;},
      '1.3':()=>(D(0,[this.rams.length,this.active,this.rams[this.active].type,0]),true),
      '1.4':()=>(D(0,[...'One ROM'].map(x=>x.charCodeAt(0)).concat(new Array(17).fill(0))),true),
      '1.5':()=>(D(0,[...'v0.8.2'].map(x=>x.charCodeAt(0)).concat(new Array(18).fill(0))),true),
      '1.6':()=>(D(0,[...this.proto,0]),true),
      '1.7':()=>{const n=a[0]||256,ad=a[1]|a[2]<<8|a[3]<<16,r=this.rams[a[4]];if(!r||n>this.cfg.sz-8)return false;D(0,[...r.data.slice(ad,ad+n)]);return true;},
      '1.8':()=>this.proto[2]>=2&&(D(0,[this.boot,0,0,0]),true),
      '1.9':()=>this.proto[2]>=5&&(D(0,[sv,this.active,0,0]),true),
      '2.0':()=>{const [n]=a;return this.poke(a);},
      '2.1':()=>this.sw(a[0]),
      '2.2':()=>this.load(a),
    }[key];
    if(!f){this.errors.push('unknown '+key);}
    this.finish(f??(()=>false), key==='2.2'?6000:40);
  }
  poke(a){const r=this.rams[a[4]],o=a[1]|a[2]<<8|a[3]<<16;if(!r||o>=r.data.length)return false;r.data[o]=a[0];if(this.loaded[0]===a[4])this.loaded=[-1,255];if(a[4]===this.active)this.served=0xFF;return true;}
  pendx(f,d){this.pend=f;this.busyUntil=this.now()+d;}
  begin(g,c){this.h(4,this.cfg.comp^255);this.tok=(this.tok+1)&0xffff;this.h(2,this.tok&255);this.h(3,this.tok>>8);this.h(0,g);this.h(1,c);}
  finish(f,d){this.pendx(()=>{const ok=!!f();this.h(5,ok?this.cfg.ok:this.cfg.ok^255);this.h(4,this.cfg.comp);if(this.exitAfter){this.exitAfter=false;this.active_=false;}},d);}
  load([ram,fl]){
    if(ram>=this.rams.length||fl>=this.images.length)return false;
    if(this.images[fl].type!==this.images[this.boot].type)return false;
    const hdr=null; this.rams[ram]=this.copy(fl);
    // on real hardware the load overwrites the header, which then gets rewritten by cmd_end
    this.loaded=[ram,fl]; if(ram===this.active)this.served=fl; return true;
  }
  sw(ram){if(!this.rams[ram])return false;this.active=ram;this.served=this.loaded[0]===ram?this.loaded[1]:0xFF;return true;}
  get clean(){const t=this.now;this.now=()=>Infinity;this.tick();this.now=t;const im=this.served===0xFF?null:this.images[this.served];return !!im&&!this.active_&&Buffer.compare(Buffer.from(im.data),Buffer.from(this.rams[this.active].data))===0;}
}
