const assert=require('assert'),fs=require('fs')
const c =new WebAssembly.Instance(new WebAssembly.Module(fs.readFileSync(process.argv[2] || 'tests.wasm'))).exports
assert.equal(c.main(),0)
const ptr=c.__heap_base.value, m=new Uint8Array(c.memory.buffer)
function packet(type,k,ch,id,data){
 let body=Buffer.from([type,1,0,k,ch,id,0,0,data.length%256,data.length>>8,...data])
 return Buffer.from([162,162,162,163,...body,body.reduce((x,y)=>x^y),170])
}
function check(n,expected){assert.deepStrictEqual([...m.slice(ptr,ptr+n)],[...expected])}
function feed(p,expected){let codes=[];for(const b of p){const r=c.ingest(b);if(r)codes.push(r)}assert.deepStrictEqual(codes,[expected])}
const version=packet(102,4,136,119,Buffer.from('DG2-680-31EQ-V100'))
const s=Buffer.alloc(296)
for(let i=0;i<31;i++){s.writeUInt16LE(1000,i*8);s.writeUInt16LE(600,i*8+2);s.writeUInt16LE(99,i*8+4)}
s.writeUInt16LE(78,250);s.writeUInt16LE(256,252);s.writeUInt16LE(4200,256);s.writeUInt16LE(19000,260)
c.resetSession()
feed(version,1)
for(let ch=0;ch<8;ch++){
 check(c.request(ch,ptr),packet(180,3,ch,0,Buffer.alloc(8)))
 feed(packet(102,3,ch,0,s),ch+2)
 assert.equal(c.valueAt(ch,34),4200);assert.equal(c.valueAt(ch,35),19000)
}
function labelFrame(slot,n=16,id=0,type=102){
 const p=packet(type,4,134,id,Buffer.alloc(n,slot))
 p[6]=slot;p[p.length-2]^=slot
 return p
}
for(let slot=1;slot<=6;slot++){
 check(c.presetLabelRequest(slot,ptr),labelFrame(slot,0,0,180))
 feed(labelFrame(slot),10+slot)
 for(let j=0;j<16;j++)assert.equal(c.labelByte(j),slot)
 feed(labelFrame(slot,15),10+slot)
 for(let j=0;j<15;j++)assert.equal(c.labelByte(j),slot)
 assert.equal(c.labelByte(15),0)
}
for(const p of [labelFrame(0),labelFrame(7),labelFrame(2,14),labelFrame(2,17),labelFrame(3,16,1)])feed(p,-1)
const badLabel=labelFrame(4);badLabel[14]^=1;feed(badLabel,-1)
assert.equal(c.ready(),1);assert.equal(c.liveCount(),0);assert.equal(c.pendingChannel(),-1)
for(let ch=0;ch<8;ch++)for(let j=0;j<296;j++)assert.equal(c.snapshotByte(ch,j),s[j])
console.log('Twelve label replies, six malformed replies and unchanged active channels passed')
for(let ch=0;ch<8;ch++)for(let b=0;b<31;b++){
 for(const q of [4,14,112,134,255,256,295]){
  const row=Buffer.from(s)
  feed(packet(102,3,ch,0,row),ch+2)
  row.writeUInt16LE(q,b*8+4)
  const group=row.slice(b*8,b*8+8)
  m.set(group,ptr+512)
  check(c.stageGroup(ch,b,ptr+512,ptr),packet(179,3,ch,b,group))
  feed(packet(100,3,ch,b,[]),10)
  check(c.request(ch,ptr),packet(180,3,ch,0,Buffer.alloc(8)))
  feed(packet(102,3,ch,0,row),ch+2)
  assert.equal(c.confirmEdit(),1)
  assert.equal(c.valueAt(ch,72+b),q)
 }
 feed(packet(102,3,ch,0,s),ch+2)
}
console.log('1736 Q changes and readbacks passed')
// Hardware save protocol simulation. No BLE transport is involved.
{
 const name=Buffer.from('Test memory'), padded=Buffer.alloc(16)
 name.copy(padded)
 function slotPacket(slot,cmd,ch,body){
  const p=packet(cmd,ch===134?4:3,ch,0,body)
  p[6]=slot;p[p.length-2]^=slot;return p
 }
 const req=(slot,ch)=>slotPacket(slot,180,ch,[])
 const old=Buffer.from(s);old[2]=99
 assert.equal(c.beginMemory(0),0);assert.equal(c.beginMemory(7),0)
 function run(slot,fault=-1,mode=''){
  assert(c.beginMemory(slot))
  assert(!c.beginMemory(1))
  assert(!c.nextMemory(ptr,311))
  let writes=0
  for(let i=0;i<28;i++){
   assert.equal(c.memoryStep(),i)
   if(i===1){
    assert.equal(c.nextMemory(ptr,312),0)
    if(mode==='cancel'){c.endMemory();assert(!writes);return}
    m.set(name,ptr+512)
    assert(!c.authorizeMemory(0,ptr+512,name.length))
    assert(!c.authorizeMemory(slot,ptr+512,16))
    assert(!c.authorizeMemory(slot,ptr+512,0))
    assert(c.authorizeMemory(slot,ptr+512,name.length))
    assert(!c.authorizeMemory(slot,ptr+512,name.length))
   }
   const title=[0,1,18,19].includes(i)
   const live=(i>=2&&i<=9)||i>=20
   const write=i>=10&&i<=18
   const ch=title?134:i<10?i-2:i<18?i-10:i-20
   const id=live?0:slot
   const body=title?padded:s
   const n=c.nextMemory(ptr,312)
   assert(!(m[ptr+4]===180 && m[ptr+6]!==0 && m[ptr+7]===3))
   check(n,write?slotPacket(slot,179,ch,body):live?packet(180,3,ch,0,Buffer.alloc(8)):req(slot,ch))
   assert(!c.nextMemory(ptr,312))
   if(write)writes++
   const data=Buffer.from(write?[]:title?(i<18?Buffer.alloc(15,65):padded.subarray(0,15)):s)
   if(i===fault){
    if(mode==='changed')data[0]^=1
    feed(slotPacket(mode==='changed'?id:7,write?100:102,ch,data),mode==='changed'?-6:-5)
    assert.equal(c.memoryStep(),i)
    if(i<10)assert.equal(writes,0)
    c.endMemory();return
   }
   feed(slotPacket(id,write?100:102,ch,data),20)
  }
  assert.equal(c.memoryStep(),28);assert.equal(writes,9)
  assert(!c.nextMemory(ptr,312));c.endMemory()
 }
 for(let slot=1;slot<=6;slot++)run(slot)
 run(1,-1,'cancel')
 for(let i=0;i<28;i++)run(3,i)
 for(let i of [1,2,3,4,9,19,20,21,22,27])run(4,i,'changed')
 for(let ch=0;ch<8;ch++)for(let j=0;j<296;j++)assert.equal(c.snapshotByte(ch,j),s[j])
 console.log('6 hardware saves simulated, cancel, 28 wrong-slot replies, 10 data mismatches and active snapshot isolation passed')
}
let count=0
for(let ch=0;ch<8;ch++)for(let f=0;f<34;f++)for(const sign of [1,-1]){
 const sample=Buffer.from(s)
 if(f==33)sample[249]=sign<0?1:0
 feed(packet(102,3,ch,0,sample),ch+2)
 const offset=f<31?8*f+2:[252,250,249][f-31]
 if(f==33)sample[249]+=sign
 else sample.writeUInt16LE(sample.readUInt16LE(offset)+sign,offset)
 const id=Math.min(f,31)
 check(c.prepareEdit(ch,f,sign,ptr),packet(179,3,ch,id,sample.slice(id*8,id*8+8)))
 feed(packet(100,3,ch,id,[]),10)
 check(c.request(ch,ptr),packet(180,3,ch,0,Buffer.alloc(8)))
 feed(packet(102,3,ch,0,sample),ch+2)
 assert.equal(c.confirmEdit(),1)
 count++
}
for(let i=0;i<256;i++){
 let p=packet(102,3,0,0,s);p[14+i]^=1;feed(p,-1)
}
console.log(count,'edit and readback cases, 256 corrupt frames passed')


let batch=0
for(let ch=0;ch<8;ch++){
 const original=Buffer.from(s)
 original[248]=1
 original[259]=3
 original[263]=3
 for(let field of [248,256,258,259,260,262,263]){
  feed(packet(102,3,ch,0,original),ch+2)
  const sample=Buffer.from(original)
  sample[field]=field===248?0:sample[field]+1
  const g=field===248?31:32
  const payload=sample.slice(g*8,g*8+8)
  m.set(payload,ptr+128)
  const sent=c.stageGroup(ch,g,ptr+128,ptr)
  check(sent,packet(179,3,ch,g,payload))
  feed(packet(100,3,ch,g,[]),10)
  check(c.request(ch,ptr),packet(180,3,ch,0,Buffer.alloc(8)))
  feed(packet(102,3,ch,0,sample),ch+2)
  assert.equal(c.confirmEdit(),1)
  batch++
 }
}
assert.equal(batch,56)
console.log('56 mute/crossover simulations passed (no tweeter guard)')
// Test the actual queue and codec using simulated transport callbacks.
c.resetSession()
feed(version,1)
const actual=Array.from({length:8},()=>Buffer.from(s))
for(let ch=0;ch<8;ch++)feed(packet(102,3,ch,0,actual[ch]),ch+2)
const target=actual.map(row=>Buffer.from(row))
function mark(ch,g,v){
 const pos=g*8+2
 target[ch].writeUInt16LE(v,pos)
 assert(c.markLive(ch,g))
}
function begin(){
 const key=c.popLive();assert(key>=0)
 const ch=Math.floor(key/33), g=key%33
 const payload=Buffer.from(target[ch].slice(g*8,g*8+8))
 m.set(payload,ptr+128)
 check(c.stageGroup(ch,g,ptr+128,ptr),packet(179,3,ch,g,payload))
 assert.equal(c.popLive(),-1)
 return {ch,g,payload}
}
function finish({ch,g,payload},ok=true){
 feed(packet(100,3,ch,g,[]),10)
 check(c.request(ch,ptr),packet(180,3,ch,0,Buffer.alloc(8)))
 if(ok)payload.copy(actual[ch],g*8)
 feed(packet(102,3,ch,0,actual[ch]),ch+2)
 assert.equal(c.confirmEdit(),ok?1:-1)
}
// Exercise both orders and every group. The counterpart stays queued
// until the first channel has been read back, even across a long delay.
let pairs=0
for(let first=0;first<8;first++)for(let group=0;group<33;group++){
 const second=first^1
 const pos=group*8+(group===32?0:2)
 const value=group===32?4201+(first%2):group===31?81+(first%2):610+(first%2)
 for(const ch of [first,second]){
  target[ch].writeUInt16LE(value,pos)
  assert(c.markLive(ch,group))
 }
 const one=begin()
 assert.equal(one.ch,first)
 assert.equal(c.liveCount(),1)
 finish(one)
 const two=begin()
 assert.equal(two.ch,second)
 finish(two)
 assert.deepStrictEqual(actual,target)
 assert.equal(c.liveCount(),0)
 pairs++
}
console.log(pairs,'paired transactions verified')
for(let ch=0;ch<8;ch++){
 s.copy(actual[ch]);s.copy(target[ch]);feed(packet(102,3,ch,0,s),ch+2)
}
mark(0,31,79)
let active=begin()
for(let i=0;i<1000;i++){
 mark(0,31,80+i%40);mark(1,31,80+i%40)
}
assert.equal(c.liveCount(),2)
assert.equal(c.validGroup(0,31,ptr+128),1)
finish(active);finish(begin());finish(begin())
assert.equal(c.liveCount(),0)
assert.deepStrictEqual(actual,target)
for(let ch=0;ch<8;ch++)for(let g=0;g<31;g++){
 for(let n=1;n<=20;n++)mark(ch,g,600+n)
}
assert.equal(c.liveCount(),248)
while(c.liveCount())finish(begin())
assert.deepStrictEqual(actual,target)
mark(4,0,601);active=begin();mark(4,1,650)
c.clearLive();finish(active)
assert.equal(c.liveCount(),0)
assert.equal(c.valueAt(4,1),620)
mark(5,1,612);active=begin();mark(5,2,625);finish(active,false)
assert.equal(c.ready(),0);assert.equal(c.liveCount(),0)
console.log('Live queue: 2000 paired targets, 4960 EQ targets, pause and failed readback passed')
// Optional local capture. Hex bytes, in chronological order, with TX and RX concatenated.
if(process.argv[3]){
 const raw=Buffer.from(fs.readFileSync(process.argv[3],'utf8').trim(),'hex')
 let k=0,matched=0,rounds=0
 function take(){let n=raw.readUInt16LE(k+12)+16,p=raw.subarray(k,k+n);k+=n;assert.equal(p.length,n);return p}
 while(k<raw.length){
  let p=take(),ch=p[8],g=p[9]
  if(p[4]===180){
   if(ch===134){
    check(c.presetLabelRequest(p[6],ptr),p)
    feed(take(),10+p[6])
    continue
   }
   if(ch===136){c.resetSession();rounds++}
   check(c.request(ch===136?-1:ch,ptr),p)
   feed(take(),ch===136?1:ch+2)
   if(c.pendingChannel()>=0){assert.equal(c.confirmEdit(),1);matched++}
  }else{
   assert.equal(p[4],179)
   m.set(p.subarray(14,22),ptr+128)
   check(c.stageGroup(ch,g,ptr+128,ptr),p)
   feed(take(),10)
  }
 }
 assert.equal(k,raw.length);assert(c.ready())
 console.log(rounds,'syncs and',matched,'recorded writes matched with readbacks')
}
