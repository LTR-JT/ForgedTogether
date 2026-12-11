-- Optional ForgeExpanded provider. Forged Together owns the socket/session.
local scripts=assert(debug.getinfo(1,'S').source:match('^@(.*[\\/])'))
return function(controller,bridge)
 local path=scripts..'../../ForgedTogether/'
 local enabled=io.open(path..'enabled.txt','rb');if not enabled then return end;enabled:close()
 local order=io.open(scripts..'../../mods.txt','rb')
 if order then local raw=order:read('*a');order:close();if ('\n'..raw..'\n'):match('\n%s*ForgedTogether%s*:%s*0[%s;]')then return end end
 local json=assert(loadfile(scripts..'../../shared/BladesongFramework/json.lua'))()
 _G.ForgedTogetherProviderSerial=(_G.ForgedTogetherProviderSerial or 0)+1
 local epoch=tostring(os.time())..':'.._G.ForgedTogetherProviderSerial
 local sequence,live,lastState=0,true,nil
 local function reply(request,ok,value)
  if not live then return end
  local raw=ModRef:GetSharedVariable('ForgedTogether:bridge_replies')
  local replies=type(raw)=='string'and #raw>0 and json.decode(raw)or {}
  assert(#replies<64,'Forge integration reply queue is full.')
  replies[#replies+1]={epoch=epoch,id=request.id,ok=ok,value=ok and value or nil,error=not ok and tostring(value)or nil}
  ModRef:SetSharedVariable('ForgedTogether:bridge_replies',json.encode(replies))
 end
 local function publish(active)
  sequence=sequence+1
  lastState={epoch=epoch,sequence=sequence,active=active~=false,swords=bridge:list(),selected=bridge:selected(),busy=bridge:busy()}
  ModRef:SetSharedVariable('ForgedTogether:bridge_state',json.encode(lastState))
 end
 local function dispatch(r)
  local a=r.args or {}
  if r.method=='configure'then controller:Configure(a[1]~=json.null and a[1]or nil)
  elseif r.method=='assign'then controller:Assign(table.unpack(a))
  elseif r.method=='connected'then bridge:setConnected(a[1])
  elseif r.method=='status'then bridge:status(a[1])
  elseif r.method=='pose'then bridge:applyPose(a[1],a[2])
  elseif r.method=='stop'then bridge:cancelDrag()
  elseif r.method=='export'then bridge:export(function(values)reply(r,true,values)end);return
  elseif r.method=='import'then bridge:import(a[1],function(values)reply(r,true,values)end,function(why)reply(r,false,why)end);return
  else error('Unknown optional Forge operation.')end
 end
 local body=bridge:addSection('Forged Together')
 bridge:label(body,'Optional shared-build integration. Lobby and camera presence run in Forged Together.')
 local name=bridge:input(body,'Player name');name:SetText(bridge:text('Player'))
 local invite=bridge:input(body,'Paste guest invite')
 local status=bridge:label(body,'Open Creative / Forged Together to create or join a lobby.')
 local roster=bridge:label(body,'')
 local function emit(kind)
  publish()
  local pending=ModRef:GetSharedVariable('ForgedTogether:command');assert(type(pending)~='string'or #pending==0,'Wait for the previous session action.')
  ModRef:SetSharedVariable('ForgedTogether:command',json.encode{type=kind,name=bridge:string(name:GetText()),invite=bridge:string(invite:GetText())})
 end
 bridge:button(body,'Host this build',function()emit('host_current')end)
 bridge:button(body,'Join (replace lineup)',function()emit('join')end)
 bridge:button(body,'Edit selected sword',function()emit('claim')end)
 bridge:button(body,'Release selected sword',function()emit('release')end)
 bridge:button(body,'Publish changes',function()emit('publish_current')end)
 bridge:button(body,'Disconnect',function()emit('leave')end)
 local previousInvite
 local function tick()
  if not live then return end
  local ok,why=pcall(function()
   local raw=ModRef:GetSharedVariable('ForgedTogether:bridge_requests')
   if type(raw)=='string'and #raw>0 then
    ModRef:SetSharedVariable('ForgedTogether:bridge_requests','');assert(#raw<=131072,'Forge request is too large.')
    for _,r in ipairs(json.decode(raw))do if r.epoch==epoch then local accepted,reason=pcall(dispatch,r);if not accepted then reply(r,false,reason)end end end
   end
   publish()
   local wire=ModRef:GetSharedVariable('ForgedTogether:state')
   if type(wire)=='string'and #wire>0 then
    local view=json.decode(wire);status:SetText(bridge:text(view.message or ''))
    if view.invite and view.invite~=previousInvite then invite:SetText(bridge:text(view.invite));previousInvite=view.invite end
    local names={};for _,p in ipairs(view.peers or {})do names[#names+1]=p.name..(p.host and ' (host)'or '')end;roster:SetText(bridge:text(table.concat(names,'\n')))
   end
  end)
  if not ok then bridge:status(tostring(why))end
  ExecuteInGameThreadWithDelay(33,tick)
 end
 publish();ExecuteInGameThreadWithDelay(33,tick)
 return function()
  if not live then return end
  local ok=pcall(publish,false);live=false
  if not ok and lastState then lastState.active=false;ModRef:SetSharedVariable('ForgedTogether:bridge_state',json.encode(lastState))end
  pcall(bridge.setConnected,bridge,false);pcall(controller.Configure,controller,nil)
 end
end
