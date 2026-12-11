'use strict';
const net=require('net');
const crypto=require('crypto');
const fs=require('fs');
const path=require('path');
const os=require('os');
const {frame,Decoder}=require('./protocol');
const {Rooms}=require('./rooms');
function createRelay(options={}) {
  const rooms=new Rooms(options),sockets=new Set();
  const server=net.createServer(socket=>{
    if(sockets.size>=32) { socket.destroy();return; }
    sockets.add(socket);socket.setNoDelay(true);
    const peer={id:crypto.randomUUID(),close:()=>{socket.end();setTimeout(()=>socket.destroy(),100).unref();},send:message=>{
      if(socket.destroyed)return;
      if(socket.writableLength>262144) { socket.destroy();return; }
      socket.write(frame(message));
    }};
    let tokens=128,last=Date.now(),failed=false;
    const authTimer=setTimeout(()=>{if(!peer.room)socket.destroy();},5000);authTimer.unref();
    const decoder=new Decoder(message=>{
      const now=Date.now();tokens=Math.min(128,tokens+(now-last)*.064);last=now;
      if(tokens<1)throw new Error('Request rate limit');tokens--;
      rooms.handle(peer,message);
    });
    socket.on('data',chunk=>{
      if(failed)return;
      try { decoder.feed(chunk); }
      catch(error) { failed=true;peer.send({type:'error',error:error.message});rooms.leave(peer);socket.end();setTimeout(()=>socket.destroy(),100).unref(); }
    });
    socket.on('error',()=>{});
    socket.on('close',()=>{clearTimeout(authTimer);sockets.delete(socket);rooms.leave(peer);});
  });
  const expiry=setInterval(()=>rooms.expire(),1000);expiry.unref();
  return {server,rooms,close:()=>new Promise(resolve=>{clearInterval(expiry);for(const s of sockets)s.destroy();server.close(resolve);})};
}
if(require.main===module) {
  const args=process.argv.slice(2),flag=(key,fallback)=>{const n=args.indexOf(key);return n<0?fallback:args[n+1];};
  const address=flag('--listen','127.0.0.1'),port=Number(flag('--port','38766'));
  if(!net.isIPv4(address)||!Number.isInteger(port)||port<1024||port>65535)throw new Error('Use an IPv4 listen address and port 1024-65535');
  const relay=createRelay();
  relay.server.on('error',error=>{console.error('Forged Together:',error.code);process.exitCode=1;});
  relay.server.listen(port,address,()=>{
    const directory=path.resolve(__dirname,'../Data');fs.mkdirSync(directory,{recursive:true});
    const interfaces=Object.values(os.networkInterfaces()).flat().filter(i=>i&&i.family==='IPv4'&&!i.internal);
    const advertised=address==='127.0.0.1'?'127.0.0.1':(interfaces[0]&&interfaces[0].address)||'127.0.0.1';
    const settings={address:advertised,port,room:'forge',token:crypto.randomBytes(24).toString('hex'),host_key:relay.rooms.hostKey};
    const temporary=path.join(directory,'relay.json.tmp');fs.writeFileSync(temporary,JSON.stringify(settings,null,2));fs.renameSync(temporary,path.join(directory,'relay.json'));
    console.log('Forged Together relay listening on '+address+':'+port+'. Keep this window open.');
    console.log('Private host settings saved in Data/relay.json. Share only the guest invite shown in game.');
  });
  let closing=false;const stop=()=>{if(!closing){closing=true;void relay.close();}};
  process.on('SIGINT',stop);process.on('SIGTERM',stop);
}
module.exports={createRelay};
