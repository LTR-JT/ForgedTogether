'use strict';
const crypto=require('crypto');
const P=require('./protocol');
function equal(a,b) {
  if(typeof a!=='string'||typeof b!=='string')return false;
  const x=crypto.createHash('sha256').update(a).digest(),y=crypto.createHash('sha256').update(b).digest();
  return crypto.timingSafeEqual(x,y);
}
class Rooms {
  constructor(options={}) { this.rooms=new Map();this.hostKey=options.hostKey||crypto.randomBytes(32).toString('hex');this.now=options.now||Date.now;this.leaseMs=15000; }
  snapshot(room) { return {type:'snapshot',version:room.version,swords:[...room.swords.values()].map(s=>this.public(s))}; }
  public(s) { return {id:s.id,word:s.word,pose:{...s.pose},revision:s.revision,owner:s.owner}; }
  broadcast(room,event) { for(const peer of room.peers.values())peer.send(event); }
  change(room,sword,removed=false) {
    room.version++;
    this.broadcast(room,{type:removed?'removed':'sword',version:room.version,...(removed?{id:sword.id}:{sword:this.public(sword)})});
  }
  roster(room) { this.broadcast(room,{type:'peers',phase:room.phase,host:room.host,room:room.key,peers:[...room.peers.values()].map(p=>({id:p.id,name:p.name,ready:!!p.ready,camera:p.camera||null}))}); }
  join(peer,message) {
    if(message.protocol!==2)throw new Error('Protocol mismatch');
    const name=P.text(message.name,32),key=P.text(message.room,32,/^[A-Za-z0-9_-]+$/);
    const build=P.text(message.build,64,/^[a-f0-9]{64}$/),token=P.text(message.token,128);
    if(token.length<24)throw new Error('Use a session token with at least 24 characters');
    let room=this.rooms.get(key);
    if(message.role==='host') {
      if(!equal(message.host_key,this.hostKey))throw new Error('Host authentication failed');
      if(room)throw new Error('Room already exists');
      if(this.rooms.size>=4)throw new Error('Room limit');
      room={id:crypto.randomUUID(),key,build,token,host:peer.id,peers:new Map(),swords:new Map(),version:0,serial:0,phase:'lobby'};
      this.rooms.set(key,room);
    }else if(message.role==='join') {
      if(!room||!equal(token,room.token))throw new Error('Room authentication failed');
      if(room.build!==build)throw new Error('Players must use the same Bladesong executable build');
      if(room.peers.size>=8)throw new Error('Player limit');
    }else throw new Error('Role must be host or join');
    peer.room=room;peer.name=name;peer.ready=false;peer.camera=null;peer.cameraAt=0;peer.lastSeq=0;peer.replies=new Map();peer.lastSeen=this.now();
    room.peers.set(peer.id,peer);
    peer.send({type:'welcome',protocol:2,peer:peer.id,host:room.host,session:room.id,name,lease_ms:this.leaseMs});
    peer.send(this.snapshot(room));
    this.roster(room);
  }
  handle(peer,message) {
    if(!peer.room) { this.join(peer,message);return; }
    if(!Number.isSafeInteger(message.seq)||message.seq<1||message.seq>2147483647)throw new Error('Invalid request sequence');
    const seq=message.seq,room=peer.room;
    peer.lastSeen=this.now();
    if(seq<=peer.lastSeq) { peer.send(peer.replies.get(seq)||{type:'ack',seq,ok:false,error:'Stale request'});return; }
    peer.lastSeq=seq;
    let reply;
    try { reply={type:'ack',seq,ok:true,...this.mutate(peer,message)}; }
    catch(error) { reply={type:'ack',seq,ok:false,error:error.message,version:room.version}; }
    peer.replies.set(seq,reply);if(peer.replies.size>64)peer.replies.delete(peer.replies.keys().next().value);
    peer.send(reply);
  }
  mutate(peer,m) {
    const room=peer.room;
    if(m.type==='away') {
      for(const sword of room.swords.values())if(sword.owner===peer.id){sword.owner=null;sword.lease=null;sword.expires=0;sword.revision++;this.change(room,sword);}
      peer.camera=null;peer.ready=false;this.roster(room);return {};
    }
    if(m.type==='ready') { if(typeof m.ready!=='boolean')throw new Error('Invalid ready state');peer.ready=m.ready;this.roster(room);return {}; }
    if(m.type==='start') {
      if(peer.id!==room.host)throw new Error('Only the host can start the Forge');
      if([...room.peers.values()].some(p=>p.id!==room.host&&!p.ready))throw new Error('Wait for every guest to be ready');
      room.phase='forge';this.roster(room);return {};
    }
    if(m.type==='presence') {
      const next=m.camera===null?null:P.pose(m.camera);
      if(next&&this.now()-peer.cameraAt<80)throw new Error('Camera updates are too frequent');
      peer.camera=next;peer.cameraAt=this.now();
      for(const other of room.peers.values())if(other!==peer)other.send({type:'presence',peer:peer.id,camera:next});
      return {};
    }
    if(m.type==='heartbeat') {
      for(const s of room.swords.values())if(s.owner===peer.id)s.expires=this.now()+this.leaseMs;
      return {};
    }
    if(m.type==='snapshot') { peer.send(this.snapshot(room));return {}; }
    if(m.type==='seed') {
      if(peer.id!==room.host)throw new Error('Only the host can publish a build');
      if(m.version!==room.version)throw new Error('Build changed; refresh before publishing');
      if(!Array.isArray(m.swords)||m.swords.length<1||m.swords.length>128)throw new Error('Build supports 1-128 swords');
      if([...room.swords.values()].some(s=>s.owner&&s.owner!==peer.id))throw new Error('Another player is editing; wait for them to release their sword');
      const staged=m.swords.map(s=>({word:P.word(s.word),pose:P.pose(s.pose)}));
      room.swords.clear();
      for(const s of staged) {
        const id='sword-'+(++room.serial);
        room.swords.set(id,{id,...s,revision:1,owner:null,lease:null,expires:0});
      }
      room.phase='forge';room.version++;this.broadcast(room,this.snapshot(room));this.roster(room);return {version:room.version};
    }
    const s=room.swords.get(m.id);if(!s)throw new Error('Sword no longer exists');
    if(m.type==='claim') {
      if(s.owner&&s.owner!==peer.id&&s.expires>this.now())throw new Error('Sword is being edited by another player');
      if(s.owner!==peer.id||s.expires<=this.now()) { s.owner=peer.id;s.lease=crypto.randomUUID();s.revision++; }
      s.expires=this.now()+this.leaseMs;this.change(room,s);
      return {id:s.id,lease:s.lease,revision:s.revision};
    }
    if(s.owner!==peer.id||s.expires<=this.now()||!equal(m.lease,s.lease))throw new Error('Acquire this sword before editing');
    if(m.type==='release') {
      s.owner=null;s.lease=null;s.expires=0;s.revision++;this.change(room,s);return {};
    }
    if(m.type!=='transform')throw new Error('Unknown operation');
    if(m.revision!==s.revision)throw new Error('Sword changed; refresh before editing');
    const next=P.pose(m.pose);
    s.pose=next;s.revision++;s.expires=this.now()+this.leaseMs;this.change(room,s);
    return {id:s.id,revision:s.revision};
  }
  leave(peer) {
    const room=peer.room;if(!room)return;
    peer.room=null;room.peers.delete(peer.id);
    if(peer.id===room.host) {
      this.rooms.delete(room.key);
      for(const other of room.peers.values()) { other.send({type:'closed',reason:'Host left the Forge'});other.room=null;other.close(); }
      room.peers.clear();return;
    }
    for(const s of room.swords.values())if(s.owner===peer.id) {
      s.owner=null;s.lease=null;s.expires=0;s.revision++;this.change(room,s);
    }
    this.roster(room);
  }
  expire() {
    for(const room of this.rooms.values()) {
      for(const peer of [...room.peers.values()])if(this.now()-peer.lastSeen>20000) { this.leave(peer);peer.close(); }
      for(const peer of room.peers.values())if(peer.camera&&this.now()-peer.cameraAt>3000) {
        peer.camera=null;this.broadcast(room,{type:'presence',peer:peer.id,camera:null});
      }
      for(const s of room.swords.values())if(s.owner&&s.expires<=this.now()) {
        s.owner=null;s.lease=null;s.expires=0;s.revision++;this.change(room,s);
      }
    }
  }
}
module.exports={Rooms};
