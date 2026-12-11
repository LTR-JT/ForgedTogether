-- Optional provider uses detached JSON requests, never cross-state game objects.
local json=assert(loadfile('GitHub/BladesongModFramework/Framework/shared/BladesongFramework/json.lua'))()
local shared,scheduled,buttons={}, {}, {}
local env=setmetatable({},{__index=_G});env._G=env
local pose={x=0,y=0,z=0,pitch=0,yaw=0,roll=0}
local bridge={connected=false}
function bridge:list()return {{local_id='local:1',pose=pose}}end
function bridge:selected()return 'local:1'end
function bridge:busy()return false end
function bridge:pose()return pose end
function bridge:applyPose(_,p)pose=p end
function bridge:cancelDrag()self.stopped=true end
function bridge:export(done)done({{local_id='local:1',word='blank',pose=pose}})end
function bridge:import(values,done)pose=values[1].pose;done(self:list())end
function bridge:setConnected(v)self.connected=v end
function bridge:status(v)self.message=v end
function bridge:addSection()return {}end
local function widget(v)local w={v=v};function w:SetText(s)self.v=s end;function w:GetText()return self.v end;return w end
function bridge:label(_,v)return widget(v)end
function bridge:input()return widget('Player')end
function bridge:text(v)return v end
function bridge:string(v)return v end
function bridge:button(_,label,fn)buttons[label]=fn end
local controller={}
function controller:Configure(v)self.config=v end
function controller:Assign(...)self.assigned={...}end
env.ModRef={GetSharedVariable=function(_,k)return shared[k]end,SetSharedVariable=function(_,k,v)assert(type(v)=='string');shared[k]=v end}
env.io={open=function(path)return {read=function()return 'ForgedTogether : 1\n'end,close=function()end}end}
env.loadfile=function(path)assert(path:match('json.lua$'));return function()return json end end
env.ExecuteInGameThreadWithDelay=function(_,fn)scheduled[#scheduled+1]=fn end
local stop=assert(loadfile('ForgedTogether/Integration/multiplayer_adapter.lua','t',env))() (controller,bridge)
local now=0
local broker=assert(loadfile('ForgedTogether/Source/ForgedTogether/Scripts/integration_bridge.lua'))().new{json=json,now=function()return now end,get=function(k)return shared[k]end,set=function(k,v)shared[k]=v end}
local session={}
function session:attach(control,actual)
 self.control=control;self.actual=actual;actual:setConnected(true)
 control:Configure{session_id='s',local_peer_id='host',authority_peer_id='host',client_collision='query'}
 control:Assign('local:1','sword-1','host')
 return function()self.lastPose=actual:pose('local:1');self.detached=true end
end
local function providerTick()now=now+.033;assert(table.remove(scheduled,1))()end
broker:poll(session);providerTick();broker:poll(session)
assert(bridge.connected and controller.config.session_id=='s'and controller.assigned[2]=='sword-1')
local detached=session.actual:pose('local:1');detached.x=999;assert(pose.x==0,'Game poses cannot leak through raw Lua tables')
local exported;session.actual:export(function(values)exported=values end);providerTick();broker:poll(session)
assert(exported[1].word=='blank'and exported[1].local_id=='local:1')
local nextPose={x=25,y=0,z=0,pitch=0,yaw=90,roll=0}
session.actual:applyPose('local:1',nextPose);providerTick();broker:poll(session);assert(pose.x==25)
local imported;session.actual:import({{word='blank',pose={x=50,y=0,z=0,pitch=0,yaw=0,roll=0}}},function(values)imported=values end,error)
providerTick();broker:poll(session);assert(imported[1].local_id=='local:1'and pose.x==50)
buttons['Edit selected sword']();assert(json.decode(shared['ForgedTogether:command']).type=='claim')
stop();broker:poll(session);assert(not bridge.connected and controller.config==nil and session.detached and session.lastPose.x==50,'Provider close must preserve final detached pose before releasing the game objects')
assert(json.decode(shared['ForgedTogether:bridge_state']).active==false)
print('PASS: optional ForgeExpanded provider, ownership, detached caches, async export/import, replicated pose and cleanup')
