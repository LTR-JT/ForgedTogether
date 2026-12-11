'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const net=require('net'),crypto=require('crypto');
const {EventEmitter}=require('events');
const {frame,Decoder,pose}=require('../Source/ForgedTogether/Server/protocol');
const {Rooms}=require('../Source/ForgedTogether/Server/rooms');
const {createRelay}=require('../Source/ForgedTogether/Server/server');
const build='a'.repeat(64),token='b'.repeat(48),hostKey='c'.repeat(48);
const zero=()=>({x:0,y:0,z:0,pitch:0,yaw:0,roll:0});
function fake(id) {return {id,messages:[],send(m){this.messages.push(structuredClone(m));},close(){this.closed=true;}};}
function hello(role='host',overrides={}) {return {type:'hello',protocol:2,role,room:'forge',name:role,build,token,host_key:hostKey,...overrides};}
test('framing tolerates splits/coalescing and refuses oversize or invalid UTF8',()=>{
  const accepted=[],wire=frame({type:'one'}),decoder=new Decoder(m=>accepted.push(m));
  for(const b of wire)decoder.feed(Buffer.from([b]));
  decoder.feed(Buffer.concat([frame({type:'two'}),frame({type:'three'})]));
  assert.deepEqual(accepted.map(m=>m.type),['one','two','three']);
  assert.throws(()=>new Decoder(()=>{}).feed(Buffer.from([0,1,0,1])));
  assert.throws(()=>new Decoder(()=>{}).feed(Buffer.from([0,0,0,1,255])));
  assert.throws(()=>pose({...zero(),x:NaN}));assert.throws(()=>pose({...zero(),roll:361}));
});
test('authentication, CAS, leases, duplicate requests and recovery',()=>{
  let now=1000;const rooms=new Rooms({hostKey,now:()=>now});
  const host=fake('host'),guest=fake('guest');rooms.handle(host,hello());
  assert.throws(()=>rooms.handle(fake('intruder'),hello('join',{token:'wrong'.repeat(8)})),/authentication/);
  assert.throws(()=>rooms.handle(fake('wrong-build'),hello('join',{build:'d'.repeat(64)})),/same Bladesong/);
  rooms.handle(guest,hello('join'));
  rooms.handle(host,{type:'seed',seq:1,version:0,swords:[{word:'blank',pose:zero()}]});
  const room=host.room,sword=[...room.swords.values()][0];
  rooms.handle(guest,{type:'claim',seq:1,id:sword.id});
  const grant=guest.messages.at(-1);assert(grant.ok&&grant.lease);
  rooms.handle(host,{type:'claim',seq:2,id:sword.id});assert.equal(host.messages.at(-1).ok,false);
  const edit={type:'transform',seq:2,id:sword.id,lease:grant.lease,revision:grant.revision,pose:{...zero(),x:35}};
  rooms.handle(guest,edit);assert.equal(sword.pose.x,35);const version=room.version;
  rooms.handle(guest,edit);assert.equal(room.version,version,'Duplicate edits cannot apply twice');
  rooms.handle(guest,{...edit,seq:3,pose:{...zero(),x:50}});assert.equal(guest.messages.at(-1).ok,false);assert.equal(sword.pose.x,35);
  rooms.handle(host,{type:'seed',seq:3,version:room.version,swords:[{word:'blank',pose:zero()}]});assert.equal(host.messages.at(-1).ok,false);
  now+=16000;rooms.expire();assert.equal(sword.owner,null);
  rooms.handle(host,{type:'claim',seq:4,id:sword.id});assert(host.messages.at(-1).ok);
  rooms.leave(guest);assert.equal(sword.owner,'host');
  rooms.leave(host);assert.equal(rooms.rooms.size,0);
});
test('invalid builds are staged before replacing the existing room state',()=>{
  const rooms=new Rooms({hostKey}),host=fake('host');rooms.handle(host,hello());
  rooms.handle(host,{type:'seed',seq:1,version:0,swords:[{word:'blank',pose:zero()}]});
  const before=rooms.snapshot(host.room);
  rooms.handle(host,{type:'seed',seq:2,version:1,swords:[{word:'blank',pose:zero()},{word:'../../path',pose:zero()}]});
  assert.equal(host.messages.at(-1).ok,false);assert.deepEqual(rooms.snapshot(host.room),before);
});
class Client extends EventEmitter {
  constructor(port) {
    super();this.messages=[];this.seq=0;this.socket=net.createConnection({host:'127.0.0.1',port});
    const decoder=new Decoder(m=>{this.messages.push(m);this.emit('message');});
    this.socket.on('data',b=>decoder.feed(b));this.socket.on('error',e=>{this.error=e;this.emit('message');});
  }
  send(m){this.socket.write(frame(m));}
  wait(predicate) {
    return new Promise((resolve,reject)=>{
      const done=()=>{if(this.error){clearTimeout(timer);this.off('message',done);reject(this.error);return;}const i=this.messages.findIndex(predicate);if(i>=0){const value=this.messages.splice(i,1)[0];clearTimeout(timer);this.off('message',done);resolve(value);}};
      const timer=setTimeout(()=>{this.off('message',done);reject(new Error('Timed out waiting for relay: '+JSON.stringify(this.messages)));},2000);
      this.on('message',done);done();
    });
  }
  async request(m){const seq=++this.seq;this.send({...m,seq});return this.wait(v=>v.type==='ack'&&v.seq===seq);}
}
test('two real TCP clients share state, reject conflicting edits and close on host loss',async t=>{
  const relay=createRelay({hostKey});await new Promise(r=>relay.server.listen(0,'127.0.0.1',r));
  t.after(()=>relay.close());const port=relay.server.address().port;
  const host=new Client(port),guest=new Client(port);t.after(()=>{host.socket.destroy();guest.socket.destroy();});
  host.send(hello());await host.wait(m=>m.type==='welcome');
  assert((await host.request({type:'seed',version:0,swords:[{word:'blank',pose:zero()}]})).ok);
  guest.send(hello('join'));const welcome=await guest.wait(m=>m.type==='welcome');assert(welcome.peer!==welcome.host);
  const snapshot=await guest.wait(m=>m.type==='snapshot');const sword=snapshot.swords[0];
  const claim=await guest.request({type:'claim',id:sword.id});assert(claim.ok);
  assert(!(await host.request({type:'claim',id:sword.id})).ok);
  const next={...zero(),y:72};assert((await guest.request({type:'transform',id:sword.id,revision:claim.revision,lease:claim.lease,pose:next})).ok);
  const event=await host.wait(m=>m.type==='sword'&&m.sword.pose.y===72);assert.equal(event.sword.owner,welcome.peer);
  host.socket.destroy();assert.equal((await guest.wait(m=>m.type==='closed')).reason,'Host left the Forge');
});
module.exports={Client,hello,zero,hostKey};
test('native Lua DLL connects to the real relay without touching game objects',async t=>{
  const path=require('path'),{spawn}=require('child_process');
  const root=path.resolve(__dirname,'../..');
  const relay=createRelay({hostKey});await new Promise(r=>relay.server.listen(0,'127.0.0.1',r));t.after(()=>relay.close());
  const host=new Client(relay.server.address().port);t.after(()=>host.socket.destroy());
  host.send(hello());await host.wait(m=>m.type==='welcome');
  assert((await host.request({type:'seed',version:0,swords:[{word:'blank',pose:zero()}]})).ok);
  const output=await new Promise((resolve,reject)=>{
    const child=spawn(path.join(root,'work/lua54.exe'),[path.join(__dirname,'native_client.lua'),root,String(relay.server.address().port)]);
    let data='';child.stdout.on('data',b=>data+=b);child.stderr.on('data',b=>data+=b);
    const timer=setTimeout(()=>{child.kill();reject(new Error('Native fixture timeout'));},10000);
    child.on('error',reject);child.on('exit',code=>{clearTimeout(timer);code===0?resolve(data):reject(new Error(data));});
  });
  assert(output.includes('Native Lua TCP handshake'));
  const changed=await host.wait(m=>m.type==='sword'&&m.sword.pose.x===123);
  assert.equal(changed.sword.pose.yaw,90);
});

test('two production Lua clients converge through the native transport and flush final edits',async t=>{
  const path=require('path'),{spawn}=require('child_process');
  const root=path.resolve(__dirname,'../..');
  const relay=createRelay({hostKey});await new Promise(r=>relay.server.listen(0,'127.0.0.1',r));t.after(()=>relay.close());
  const children=[];t.after(()=>{for(const child of children)child.kill();});
  const run=role=>new Promise((resolve,reject)=>{
    const child=spawn(path.join(root,'work/lua54.exe'),[path.join(__dirname,'native_session.lua'),root,String(relay.server.address().port),role]);children.push(child);
    let output='';child.stdout.on('data',b=>output+=b);child.stderr.on('data',b=>output+=b);
    const timer=setTimeout(()=>{child.kill();reject(new Error(role+' session timeout: '+output));},12000);
    child.on('error',reject);child.on('exit',code=>{clearTimeout(timer);code===0?resolve(output):reject(new Error(role+': '+output));});
  });
  const hosting=run('host');
  // Wait for the relay's actual room, rather than racing the native handshake.
  const deadline=Date.now()+3000;
  while(!relay.rooms.rooms.has('forge')){assert(Date.now()<deadline,'Host did not create a room');await new Promise(r=>setTimeout(r,10));}
  const [hostOutput,guestOutput]=await Promise.all([hosting,run('join')]);
  assert.match(hostOutput,/PASS: Lua host/);assert.match(guestOutput,/PASS: Lua guest/);
});

test('lobby readiness, camera presence, stale hiding and returning to lobby',()=>{
 let now=1000;const rooms=new Rooms({hostKey,now:()=>now}),host=fake('host'),guest=fake('guest');
 rooms.handle(host,hello());rooms.handle(guest,hello('join'));
 assert.equal(host.room.phase,'lobby');
 rooms.handle(host,{type:'start',seq:1});assert.equal(host.messages.at(-1).ok,false);
 rooms.handle(guest,{type:'ready',seq:1,ready:true});
 rooms.handle(host,{type:'start',seq:2});assert(host.messages.at(-1).ok);assert.equal(host.room.phase,'forge');
 rooms.handle(host,{type:'seed',seq:3,version:0,swords:[{word:'blank',pose:zero()}]});
 rooms.handle(guest,{type:'presence',seq:2,camera:{...zero(),x:120,yaw:45}});
 assert.equal(host.messages.at(-1).type,'presence');assert.equal(host.messages.at(-1).peer,'guest');assert.equal(host.messages.at(-1).camera.x,120);
 rooms.handle(guest,{type:'presence',seq:3,camera:{...zero(),x:NaN}});assert.equal(guest.messages.at(-1).ok,false);
 rooms.handle(guest,{type:'presence',seq:4,camera:{...zero(),x:999}});assert.equal(guest.messages.at(-1).ok,false,'Presence must be rate limited');
 now+=3100;rooms.expire();assert.equal(host.messages.at(-1).camera,null);
 const sword=[...host.room.swords.values()][0];rooms.handle(guest,{type:'claim',seq:5,id:sword.id});assert.equal(sword.owner,'guest');
 rooms.handle(guest,{type:'away',seq:6});assert.equal(sword.owner,null);assert.equal(host.room.peers.size,2);assert.equal(guest.ready,false);
 rooms.leave(guest);assert.equal(host.messages.at(-1).peers.length,1);
 assert.throws(()=>rooms.handle(fake('old'),{...hello('join'),protocol:1}),/Protocol mismatch/);
});
