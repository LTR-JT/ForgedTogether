'use strict';
// Read-only observer for a user-started local game session. Never acquires swords.
const fs=require('fs'),net=require('net'),path=require('path');
const {frame,Decoder}=require('../Source/ForgedTogether/Server/protocol');
const settings=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
const output=process.argv[3];
const build='7e8639a455a57678d8aef90dc72d4b8be2caedf86911f2a3a1e2b1dfe0c2663d';
const socket=net.createConnection({host:'127.0.0.1',port:settings.port});
let peer,host,seq=0,initial=new Map(),ready=false,finished=false,heartbeat;
const report={gameBuild:26945672,readOnly:true,receivedSnapshot:false,receivedMovement:false};
function save(){fs.writeFileSync(output,JSON.stringify(report,null,2)+'\n');}
function finish(error){
 if(finished)return;finished=true;clearTimeout(timer);clearInterval(heartbeat);
 if(error){report.error=error.message;console.error(error.message);process.exitCode=1;}
 save();socket.end();setTimeout(()=>socket.destroy(),100).unref();
}
const decoder=new Decoder(m=>{
 if(m.type==='error'||m.type==='closed')return finish(new Error(m.error||m.reason));
 if(m.type==='welcome'){peer=m.peer;host=m.host;if(peer===host)throw new Error('Observer must join as a guest');}
 if(m.type==='snapshot'){
  if(!peer||!m.swords.length)throw new Error('Host did not publish a build');
  for(const sword of m.swords){
   if(!sword.id||!sword.word||!['x','y','z','pitch','yaw','roll'].every(k=>Number.isFinite(sword.pose[k])))throw new Error('Invalid game-host sword');
   initial.set(sword.id,sword.pose);
  }
  ready=true;report.receivedSnapshot=true;report.swordCount=m.swords.length;report.version=m.version;save();
  console.log('PASS: read-only guest received '+m.swords.length+' sword(s) from the actual game host. Waiting for a host movement.');
 }
 if(m.type==='sword'&&ready){
  const previous=initial.get(m.sword.id);
  if(previous&&Object.keys(previous).some(k=>Math.abs(previous[k]-m.sword.pose[k])>.0001)){
   report.receivedMovement=true;report.movementOwnerIsHost=m.sword.owner===host;report.finalPose=m.sword.pose;report.version=m.version;
   console.log('PASS: actual Forge movement reached the guest through the relay.');finish();
  }
 }
});
socket.on('connect',()=>{
 socket.write(frame({type:'hello',protocol:2,role:'join',room:settings.room,token:settings.token,build,name:'Local validation probe'}));
 heartbeat=setInterval(()=>socket.write(frame({type:'heartbeat',seq:++seq})),3000);
});
socket.on('data',b=>{try{decoder.feed(b);}catch(e){finish(e);}});
socket.on('error',finish);socket.on('close',()=>{if(!finished)finish(new Error('Relay closed before the movement check'));});
const timer=setTimeout(()=>{report.note='Snapshot verified; no movement observed during the test window.';console.log(report.note);finish();},120000);
