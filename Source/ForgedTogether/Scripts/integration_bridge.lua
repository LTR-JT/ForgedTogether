-- Scalar-only optional Forge integration. No actors or Lua objects cross states.
local M={}
function M.new(o)
 local self={pending={},serial=0}
 local function send(epoch,method,args,done,failed)
  self.serial=self.serial+1;local id=self.serial
  local raw=o.get('ForgedTogether:bridge_requests')
  local queue=type(raw)=='string'and #raw>0 and o.json.decode(raw)or {}
  assert(#queue<64,'Forge integration queue is full.')
  queue[#queue+1]={epoch=epoch,id=id,method=method,args=args or {}}
  local wire=o.json.encode(queue);assert(#wire<=131072,'Forge integration message is too large.')
  o.set('ForgedTogether:bridge_requests',wire)
  if done or failed then self.pending[id]={epoch=epoch,done=done,failed=failed,time=o.now()}end
 end
 function self:poll(session)
  local raw=o.get('ForgedTogether:bridge_state')
  local cache=type(raw)=='string'and #raw>0 and #raw<=131072 and o.json.decode(raw)or nil
  if cache and cache.epoch and cache.sequence~=self.sequence then self.sequence=cache.sequence;self.seen=o.now()end
  if cache and cache.epoch and self.seen and o.now()-self.seen>2 then cache=nil end
  if cache and self.holder and cache.epoch==self.epoch then self.holder.cache=cache end
  local epoch=cache and cache.active~=false and cache.epoch or nil
  if epoch~=self.epoch then
   if self.detach then self.detach();self.detach=nil end
   self.epoch=epoch;self.pending={};self.sequence=cache and cache.sequence
   if epoch then
    local holder={cache=cache};self.holder=holder
    local controller={Configure=function(_,value)send(epoch,'configure',{value or o.json.null})end,Assign=function(_,...)send(epoch,'assign',{...})end}
    local actual={}
    function actual:busy()return holder.cache.busy==true end
    function actual:setConnected(value)send(epoch,'connected',{value})end
    function actual:status(value)send(epoch,'status',{value})end
    function actual:pose(handle)
     for _,entry in ipairs(holder.cache.swords)do if entry.local_id==handle then return entry.pose end end
     error('Optional Forge integration has not published this sword yet.')
    end
    function actual:selected()return holder.cache.selected end
    function actual:applyPose(handle,pose)send(epoch,'pose',{handle,pose})end
    function actual:cancelDrag()send(epoch,'stop')end
    function actual:export(done)send(epoch,'export',nil,done,function(why)session.message=why;session.publishing=false end)end
    function actual:import(values,done,failed)send(epoch,'import',{values},done,failed)end
    function actual:presence()end
    self.detach=session:attach(controller,actual)
   end
  end
  if epoch and self.holder then self.holder.cache=cache end
  local replies=o.get('ForgedTogether:bridge_replies')
  if type(replies)=='string'and #replies>0 then
   o.set('ForgedTogether:bridge_replies','');assert(#replies<=131072,'Forge reply is too large.')
   for _,reply in ipairs(o.json.decode(replies))do
    local pending=self.pending[reply.id];self.pending[reply.id]=nil
    if not pending and not reply.ok and reply.epoch==self.epoch then session.message=tostring(reply.error)end
    if pending and pending.epoch==reply.epoch then
     if reply.ok then if pending.done then pending.done(reply.value)end
     elseif pending.failed then pending.failed(tostring(reply.error))end
    end
   end
  end
  for id,pending in pairs(self.pending)do if o.now()-pending.time>130 then self.pending[id]=nil;if pending.failed then pending.failed('Forge integration timed out.')end end end
 end
 return self
end
return M
