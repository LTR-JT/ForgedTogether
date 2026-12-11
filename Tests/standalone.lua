-- Boot the real Forged Together main/service with MultiBlade absent/disabled.
local json=assert(loadfile('GitHub/BladesongModFramework/Framework/shared/BladesongFramework/json.lua'))()
local actual_loadfile=loadfile
local root='ForgedTogether/Source/ForgedTogether/Scripts/'
local queue,shared,opened={}, {}, {}
local now=0
local net={messages={},sent={},state=0,connections=0}
function net:connect()self.state=2;self.connections=self.connections+1 end
function net:status()return self.state end
function net:receive()return table.remove(self.messages,1)end
function net:send(v)self.sent[#self.sent+1]=v end
function net:close()self.state=0 end
local ambient={}
function ambient:camera()return self.value end
function ambient:presence(peers,peer)self.peers=peers;self.peer=peer end
local framework={Ready=function(fn)fn()end,GetCompatibilityProfile=function()return 'known'end,BindMod=function(id)assert(id=='ForgedTogether');return true end,GetCompatibilityData=function()return {sha256=string.rep('a',64)}end}
local env=setmetatable({},{__index=_G});env._G=env
function framework.CheckGameCompatibility()return true end
function framework.GetGameService(name)assert(name=='game.clock');return function()return now end end
local function safe(path)assert(not path:find('MultiBlade',1,true),'Forged Together attempted to read a mandatory ForgeExpanded file: '..path);opened[#opened+1]=path end
function env.loadfile(path)
 safe(path)
 if path:match('api.lua$')then return function()return framework end
 elseif path:match('json.lua$')then return function()return json end
 elseif path:match('transport.lua$')then return function()return net end
 elseif path:match('forge_presence.lua$')then return function()return function()return ambient end end
 end
 local name=path:match('([^/\\]+)$');return actual_loadfile(root..name,'t',env)
end
local relay={address='127.0.0.1',port=38766,room='forge',token=string.rep('b',48),host_key=string.rep('c',48)}
env.io={open=function(path)
 safe(path);local value=path:match('mods.txt$')and 'MultiBlade : 0\n'or path:match('relay.json$')and json.encode(relay)or ''
 return {read=function()return value end,close=function()end}
end}
env.ModRef={GetSharedVariable=function(_,key)return shared[key]end,SetSharedVariable=function(_,key,value)assert(type(value)=='string');shared[key]=value end}
env.ExecuteInGameThreadWithDelay=function(_,callback)queue[#queue+1]=callback end
env.StaticFindObject=function()return {GetRealTimeSeconds=function()return now end}end
env.require=function(name)assert(name=='UEHelpers');return {GetWorld=function()return {}end}end
assert(actual_loadfile(root..'main.lua','t',env))()
assert(env.ForgedTogetherService and net.connections==0,'Standalone startup must not open a socket')
local function tick()now=now+.1;assert(table.remove(queue,1))()end
tick();assert(json.decode(shared['ForgedTogether:state']).integration=='presence')
shared['ForgedTogether:command']=json.encode{type='host',name='Independent'};tick();assert(net.connections==1)
net.messages={{type='welcome',protocol=2,peer='host',host='host',session='standalone'},{type='snapshot',version=0,swords={}},{type='peers',phase='lobby',peers={{id='host',name='Independent',ready=false}}}};tick()
assert(json.decode(shared['ForgedTogether:state']).connected)
shared['ForgedTogether:command']=json.encode{type='start'};tick()
net.messages={{type='peers',phase='forge',peers={{id='host',name='Independent',ready=false},{id='guest',name='Guest',ready=true}}}}
ambient.value={x=10,y=20,z=30,pitch=0,yaw=45,roll=0};tick();tick()
local sent=false;for _,message in ipairs(net.sent)do if message.type=='presence'then sent=true end end
assert(sent and ambient.peer=='host','Standalone session must send and draw camera presence without a sword provider')
net.messages={{type='presence',peer='guest',camera={x=15,y=25,z=35,pitch=0,yaw=90,roll=0}}};tick()
assert(ambient.peers.guest.camera.x==15)
local metadata=json.decode(assert(io.open('ForgedTogether/Source/ForgedTogether/mod.json')):read('*a'))
assert(metadata.dependencies.MultiBlade==nil and metadata.optional_dependencies.MultiBlade)
print('PASS: real standalone startup, independent lobby and presence, no automatic connection, no ForgeExpanded file access or mandatory dependency')
