-- Forged Together owns one independent session; survives lobby/Forge changes.
local Client=...
local M={}
function M.new(o)
 local self={message='Create or join a private LAN lobby.',epoch=0}
 local bridge={}
 function bridge:busy()return not self.owner.frozen and (not self.owner.actual or self.owner.actual:busy())end
 bridge.owner=self
 for _,method in ipairs({'selected','import','cancelDrag'})do
  bridge[method]=function(_,...)local actual=self.actual;if actual and actual[method]then return actual[method](actual,...)end end
 end
 function bridge:camera()if o.ambient then return o.ambient:camera()elseif self.owner.actual and self.owner.actual.camera then return self.owner.actual:camera()end end
 function bridge:presence(...)if o.ambient then return o.ambient:presence(...)elseif self.owner.actual then return self.owner.actual:presence(...)end end
 function bridge:pose(handle)if self.owner.frozen then return self.owner.frozen[handle]end;return self.owner.actual:pose(handle)end
 function bridge:applyPose(handle,value)if not self.owner.frozen and self.owner.actual then self.owner.actual:applyPose(handle,value)end end
 function bridge:setConnected(value)self.owner.connected=value;if self.owner.actual then self.owner.actual:setConnected(value)end end
 function bridge:status(value)self.owner.message=value;if self.owner.actual then self.owner.actual:status(value)end;if self.owner.sink then self.owner.sink(value)end end
 local controller={}
 function controller:Configure(value)self.owner.configuration=value;if self.owner.controller then self.owner.controller:Configure(value)end end
 function controller:Assign(...)if self.owner.controller and not self.owner.frozen then self.owner.controller:Assign(...)end end
 controller.owner=self
 self.client=Client.new{transport=o.transport,controller=controller,bridge=bridge}
 function self:attach(control,actual,sink)
  assert(not self.actual,'A Forge bridge is already attached.')
  self.epoch=self.epoch+1;self.controller=control;self.actual=actual;self.sink=sink
  actual:setConnected(self.client.running==true)
  if self.configuration then control:Configure(self.configuration)end
  if not self.frozen then
   self.client.importToken=(self.client.importToken or 0)+1;self.client.importing=false
   self.client.bound=nil;self.client.handles={};self.client.assignments={};self.client.seed=nil
   self.client.needImport=#self.client.order>0
  end
  bridge:status(self.message)
  local epoch=self.epoch
  return function()
   if self.epoch~=epoch then return end
   self.epoch=self.epoch+1
   if self.client.running and self.client.session then
    self.frozen={};self.detachDeadline=o.now()+3
    for _,handle in pairs(self.client.handles)do self.frozen[handle]=actual:pose(handle)end
   end
   actual:presence({},nil,0);actual:setConnected(false);control:Configure(nil)
   self.actual=nil;self.controller=nil;self.sink=nil;self.configuration=nil
   -- Recreate the configuration for the next Forge without retaining UObjects.
   if self.client.session then self.configuration={session_id=self.client.session,local_peer_id=self.client.peer,authority_peer_id=self.client.host,client_collision='query'}end
   self.client.importToken=(self.client.importToken or 0)+1;self.client.importing=false
   self.client.bound=nil;self.client.needImport=false
   if not self.frozen then self.client.handles={};self.client.assignments={};self.client.leases={}end
  end
 end
 function self:identity(settings,name)
  settings.name=name;settings.build=o.build();return settings
 end
 function self:host(name,seed)
  self.name=name
  local settings=o.relay();self.invite=table.concat({'FT1',settings.address,tostring(settings.port),settings.room,settings.token},'|')
  settings.address='127.0.0.1';settings.role='host'
  self.client:start(self:identity(settings,name),seed,o.now())
 end
 function self:join(name,invite)
  self.name=name
  local address,port,room,token=invite:match('^FT1|([%d%.]+)|(%d+)|([%w_-]+)|([%w_-]+)$')
  assert(address,'Paste a complete FT1 guest invite.')
  self.invite=invite
  self.client:start(self:identity({role='join',address=address,port=assert(math.tointeger(tonumber(port))),room=room,token=token},name),nil,o.now())
 end
 function self:publishCurrent(name)
  assert(self.actual,'Open a Forge build first.')
  local epoch=self.epoch
  self.actual:export(function(seed)
   if self.epoch~=epoch then return end
   local ok,why=pcall(function()
    if self.client.running then self.client:publish(seed)else self:host(name,seed)end
   end)
   if not ok then bridge:status(tostring(why))end
  end)
 end
 function self:command(c)
  if c.type=='host'then self:host(c.name)
  elseif c.type=='join'then self:join(c.name,c.invite)
  elseif c.type=='ready'then self.client:request{type='ready',ready=c.ready}
  elseif c.type=='start'then self.client:request{type='start'}
  elseif c.type=='claim'then self.client:claim()
  elseif c.type=='release'then self.client:release()
  elseif c.type=='host_current'or c.type=='publish_current'then self:publishCurrent(c.name)
  elseif c.type=='leave'then self.client:leave()
  else error('Unknown lobby command.')end
 end
 function self:tick(now)
  if self.frozen then for sid in pairs(self.client.leases)do self.client.releasing[sid]=true end end
  self.client:tick(now)
  if self.frozen then
   if not self.client.running or (not next(self.client.leases)and not next(self.client.pending))then
    if self.client.running and self.client.session then self.client:request{type='away'}end
    self.frozen=nil;self.client.handles={};self.client.assignments={};self.client.needImport=#self.client.order>0
   elseif now>=self.detachDeadline then
    self.frozen=nil;self.client:disconnect('Final Forge edits were not acknowledged. Your local swords are preserved.')
   end
  end
  if not self.frozen and self.actual and not self.actual:busy()and self.client.running and self.client.peer==self.client.host and self.client.phase=='forge'and #self.client.order==0 and not self.publishing then
   self.publishing=true;self:publishCurrent(self.client.name or 'Player')
  end
  if #self.client.order>0 or not self.client.running then self.publishing=false end
 end
 function self:view()
  local c=self.client;local peers={}
  for _,p in pairs(c.peers or {})do peers[#peers+1]={id=p.id,name=p.name,ready=p.ready,host=p.id==c.host}end
  table.sort(peers,function(a,b)if a.host~=b.host then return a.host end;return a.name<b.name end)
  return {running=c.running==true,connected=c.session~=nil,phase=c.phase or 'lobby',host=c.peer~=nil and c.peer==c.host,local_peer=c.peer,peers=peers,message=self.message,invite=self.invite,swords=#c.order,attached=self.actual~=nil,integration=self.actual and 'forgeexpanded'or 'presence',name=self.name}
 end
 return self
end
return M
