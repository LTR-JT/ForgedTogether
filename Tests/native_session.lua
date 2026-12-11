-- Two separate Lua processes exercise the production client and WinSock DLL.
-- Geometry is represented by detached poses; this does not pretend to run UE.
local root,port,role=assert(arg[1]),assert(math.tointeger(arg[2])),assert(arg[3])
local json=assert(loadfile(root..'/GitHub/BladesongModFramework/Framework/shared/BladesongFramework/json.lua'))()
local layout=assert(loadfile(root..'/MultiBlade/Source/MultiBlade/Scripts/layout.lua'))()
local controller=assert(loadfile(root..'/MultiBlade/Source/MultiBlade/Scripts/multiplayer.lua'))().new()
local transport=assert(loadfile(root..'/ForgedTogether/Source/ForgedTogether/Scripts/transport.lua'))(root..'/ForgedTogether/Source/ForgedTogether/Scripts/forged-together-transport.dll',json)
local Client=assert(loadfile(root..'/ForgedTogether/Source/ForgedTogether/Scripts/client.lua'))(json,layout)
local function pose(x)return {x=x or 0,y=0,z=0,pitch=0,yaw=0,roll=0}end
local bridge={entries={{pose=pose(),word='blank'},{pose=pose(50),word='One-Two-Three'}},imports=0}
function bridge:list()
 local result={};for _,entry in ipairs(self.entries)do result[#result+1]={local_id=controller:Track(entry).local_id,pose=layout.pose(entry.pose),word=entry.word}end;return result
end
function bridge:entry(handle)for _,entry in ipairs(self.entries)do if controller:Info(entry).local_id==handle then return entry end end;error('Unknown local sword')end
function bridge:pose(handle)return layout.pose(self:entry(handle).pose)end
function bridge:applyPose(handle,value)self:entry(handle).pose=assert(layout.pose(value))end
function bridge:selected()return self:list()[1].local_id end
function bridge:camera()return pose(role=='host'and -100 or -200)end
function bridge:presence(peers,local_peer)
 for id,peer in pairs(peers)do if id~=local_peer and peer.camera then self.sawPeerCamera=true end end
end
function bridge:cancelDrag()end
function bridge:setConnected(value)self.connected=value end
function bridge:status(value)self.message=value end
function bridge:import(values,done)
 self.imports=self.imports+1
 for _,entry in ipairs(self.entries)do controller:Forget(entry)end
 self.entries={};for _,value in ipairs(values)do self.entries[#self.entries+1]={pose=layout.pose(value.pose),word=value.word}end
 done(self:list())
end
local client=Client.new{transport=transport,controller=controller,bridge=bridge}
client:start({address='127.0.0.1',port=port,role=role,name='Lua '..role,room='forge',token=string.rep('b',48),host_key=string.rep('c',48),build=string.rep('a',64)},role=='host'and bridge:list()or nil,os.clock())
local phase,deadline=0,os.clock()+8
while os.clock()<deadline do
 local now=os.clock();client:tick(now)
 if role=='host'then
  if client.bound and phase==0 then
   assert(bridge.imports==0,'Host must retain original local sword objects')
   assert(client.model[client.order[2]].word=='one-two-three','Magic Words must normalize before host binding')
   phase=1
  elseif phase==1 then
   local sword=client.model[client.order[1]]
   if sword.pose.x==145 and not sword.owner and bridge.sawPeerCamera then client:claim();phase=2 end
  elseif phase==2 and client.leases[client.order[1]]then
   assert(controller:CanEdit(bridge.entries[1]))
   bridge.entries[1].pose.y=88;client:leave();phase=3
  elseif phase==3 and not client.running then
   assert(bridge.entries[1].pose.x==145 and bridge.entries[1].pose.y==88 and bridge.sawPeerCamera)
   assert(bridge.message:find('Final shared positions were saved',1,true),bridge.message)
   print('PASS: Lua host preserved geometry, received guest final pose, acquired sword, flushed final edit and disconnected.');return
  end
 else
  if client.bound and phase==0 then
   assert(bridge.imports==1 and #bridge.entries==2 and not controller:CanEdit(bridge.entries[1]))
   client:claim();phase=1
  elseif phase==1 and client.leases[client.order[1]]then
   assert(controller:CanEdit(bridge.entries[1])and not controller:CanEdit(bridge.entries[2]))
   bridge.entries[1].pose.x=123;bridge.entries[1].pose.yaw=90
   client:flush();bridge.entries[1].pose.x=145;client:release();phase=2
  elseif phase==2 and not client.running then
   assert(bridge.message=='Host left the Forge',bridge.message)
   assert(bridge.entries[1].pose.x==145 and bridge.entries[1].pose.y==88 and bridge.entries[1].pose.yaw==90,'Both peers must converge before host close')
   assert(not bridge.connected and bridge.sawPeerCamera,'Guest must receive the host camera pose before disconnect')
   print('PASS: Lua guest imported build, acquired one sword, flushed release, received host pose and host-close reason.');return
  end
 end
 if not client.running and phase<3 and role=='host'then error(bridge.message)end
end
client:disconnect();error('Two-Lua fixture timed out: '..role..' phase '..phase..' status '..tostring(bridge.message))
