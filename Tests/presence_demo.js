'use strict';
// Local visual fixture, explicitly named Camera test. It never claims swords.
const fs=require('fs'),net=require('net');
const {frame,Decoder}=require('../Source/ForgedTogether/Server/protocol');
const settings=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
const socket=net.createConnection({host:'127.0.0.1',port:settings.port});
let seq=0,host,hostCamera,closed=false,lastSummary=false;
function send(m){if(!closed)socket.write(frame({...m,seq:++seq}));}
const decoder=new Decoder(m=>{
 if(m.type==='error'||m.type==='closed'){console.log('Test camera ended: '+(m.error||m.reason));stop();}
 if(m.type==='welcome'){host=m.host;send({type:'ready',ready:true});console.log('Camera test joined the lobby and is ready.');}
 if(m.type==='peers'){const p=m.peers.find(p=>p.id===host);if(p)hostCamera=p.camera;}
 if(m.type==='presence'&&m.peer===host)hostCamera=m.camera;
});
socket.on('connect',()=>socket.write(frame({type:'hello',protocol:2,role:'join',name:'Camera test',room:settings.room,token:settings.token,build:'7e8639a455a57678d8aef90dc72d4b8be2caedf86911f2a3a1e2b1dfe0c2663d'})));
socket.on('data',b=>{try{decoder.feed(b);}catch(e){console.error(e.message);stop();}});
socket.on('error',e=>{console.error(e.message);stop();});
function stop(){if(closed)return;closed=true;clearInterval(camera);clearInterval(heartbeat);clearTimeout(timer);socket.end();setTimeout(()=>socket.destroy(),100).unref();}
const camera=setInterval(()=>{
 if(!hostCamera)return;
 const p=hostCamera,pitch=p.pitch*Math.PI/180,yaw=p.yaw*Math.PI/180;
 const forward={x:Math.cos(pitch)*Math.cos(yaw),y:Math.cos(pitch)*Math.sin(yaw),z:Math.sin(pitch)};
 const right={x:-Math.sin(yaw),y:Math.cos(yaw),z:0};
 send({type:'presence',camera:{x:p.x+forward.x*150+right.x*70,y:p.y+forward.y*150+right.y*70,z:p.z+forward.z*150,pitch:-p.pitch,yaw:((p.yaw+360)%360),roll:0}});
 if(!lastSummary){lastSummary=true;console.log('Camera test is sending a visible camera position ahead and to the right of the host view.');}
},200);
const heartbeat=setInterval(()=>send({type:'heartbeat'}),3000);
const timer=setTimeout(stop,240000);
process.on('SIGINT',stop);process.on('SIGTERM',stop);
