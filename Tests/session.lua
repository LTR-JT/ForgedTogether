local json=assert(loadfile('GitHub/BladesongModFramework/Framework/shared/BladesongFramework/json.lua'))()
local layout=assert(loadfile('MultiBlade/Source/MultiBlade/Scripts/layout.lua'))()
local Client=assert(loadfile('ForgedTogether/Source/ForgedTogether/Scripts/client.lua'))(json,layout)
local Session=assert(loadfile('ForgedTogether/Source/ForgedTogether/Scripts/session.lua'))(Client)
local now=0
local net={sent={},messages={}}
function net:connect()self.state=2 end
function net:status()return self.state end
function net:send(m)self.sent[#self.sent+1]=json.decode(json.encode(m))end
function net:receive()return table.remove(self.messages,1)end
function net:close()self.state=0 end
local session=Session.new{transport=net,now=function()return now end,build=function()return string.rep('a',64)end,relay=function()return {address='192.168.1.4',port=38766,room='forge',token=string.rep('b',48),host_key=string.rep('c',48)}end}
local zero={x=0,y=0,z=0,pitch=0,yaw=0,roll=0}
session:host('Host');assert(net.state==2 and session.invite:find('192.168.1.4',1,true))
net.messages={{type='welcome',protocol=2,peer='host',host='host',session='lobby-1'},{type='snapshot',version=0,swords={}},{type='peers',phase='lobby',peers={{id='host',name='Host',ready=false}}}}
now=.1;session:tick(now);assert(session.client.session and #net.sent==1,'Lobby connection must not require an open Forge or publish a seed')
local actual={imports=0}
function actual:busy()return false end
function actual:setConnected(v)self.connected=v end
function actual:status(m)self.message=m end
function actual:presence()self.cleared=true end
function actual:export(done)done({{word='blank',pose=zero,local_id='local:1'}})end
function actual:pose()return zero end
function actual:applyPose()end
function actual:import(_,done)self.imports=self.imports+1;done({{local_id='local:1'}})end
local controller={}
function controller:Configure(v)self.config=v end
function controller:Assign(...)self.assigned={...}end
session:command{type='start'}
net.messages={{type='peers',phase='forge',peers={{id='host',name='Host',ready=true}}}}
local detach=session:attach(controller,actual);now=.2;session:tick(now)
assert(net.sent[#net.sent].type=='seed'and actual.connected)
net.messages={{type='snapshot',version=1,swords={{id='sword-1',word='blank',pose=zero,revision=1,owner=json.null}}}}
now=.3;session:tick(now);assert(actual.imports==0 and controller.assigned,'Host geometry should bind without importing itself')
detach();assert(session.client.running and not session.actual and not actual.connected and session.frozen,'Returning to the lobby must preserve TCP and release editing')
-- Clear expected request acknowledgments, then reattach to new local geometry.
for seq in pairs(session.client.pending)do net.messages[#net.messages+1]={type='ack',seq=seq,ok=true}end
now=.4;session:tick(now)
local second={};for key,value in pairs(actual)do second[key]=value end;second.imports=0
local detach2=session:attach(controller,second);now=.5;session:tick(now);assert(second.imports==1,'Reentering Forge must rebind fresh local geometry')
detach2();for seq in pairs(session.client.pending)do net.messages[#net.messages+1]={type='ack',seq=seq,ok=true}end
now=.6;session:tick(now);session:command{type='leave'};now=.7;session:tick(now);assert(not session.client.running)
print('PASS: persistent lobby, deferred host seed, Forge attach/detach, lock release, fresh geometry rebind and leave')
