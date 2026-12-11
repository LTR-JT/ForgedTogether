-- Owned by Forged Together; no sockets are opened until a user command.
return function(o)
 local path=o.scripts..'../'
 local file=io.open(path..'enabled.txt','rb');if not file then return end;file:close()
 local order=io.open(o.scripts..'../../mods.txt','rb')
 if order then local value=order:read('*a');order:close();if ('\n'..value..'\n'):match('\n%s*ForgedTogether%s*:%s*0[%s;]')then return end end
 local transport=assert(loadfile(path..'Scripts/transport.lua'))(path..'Scripts/forged-together-transport.dll',o.json)
 local Client=assert(loadfile(path..'Scripts/client.lua'))(o.json,o.layout)
 local Session=assert(loadfile(path..'Scripts/session.lua'))(Client)
 local raw_now=o.now
 local last,clock=nil,0
 local ambient=assert(loadfile(o.scripts..'forge_presence.lua'))(){framework=o.framework,scripts=o.scripts,wire=o.layout}
 local service=Session.new{ambient=ambient,transport=transport,now=function()return clock end,build=function()return o.framework.GetCompatibilityData().sha256 end,relay=function()
  local f=assert(io.open(path..'Data/relay.json','rb'),'Run ForgedTogether/Start Host LAN.cmd first.')
  local raw=f:read(4097);f:close();assert(#raw<=4096,'Relay settings are too large.')
  return o.json.decode(raw)
 end}
 local broker=assert(loadfile(o.scripts..'integration_bridge.lua'))().new{json=o.json,now=function()return clock end,get=function(k)return ModRef:GetSharedVariable(k)end,set=function(k,v)ModRef:SetSharedVariable(k,v)end}
 local function tick()
  local valid,raw=pcall(raw_now);if not valid or type(raw)~='number'or raw~=raw then raw=last or 0 end
  clock=clock+(last and math.max(0,math.min(1,raw-last))or 0);last=raw
  local ok,why=pcall(function()
   broker:poll(service)
   local wire=ModRef:GetSharedVariable('ForgedTogether:command')
   if type(wire)=='string'and #wire>0 then
    ModRef:SetSharedVariable('ForgedTogether:command','')
    assert(#wire<=4096,'Lobby command is too large.')
    local accepted,reason=pcall(service.command,service,o.json.decode(wire));if not accepted then service.message=tostring(reason)end
   end
   service:tick(clock)
  end)
  if not ok then service.message=tostring(why);if service.client.running then service.client:disconnect('Session stopped: '..tostring(why))end end
  ModRef:SetSharedVariable('ForgedTogether:state',o.json.encode(service:view()))
  ExecuteInGameThreadWithDelay(33,tick)
 end
 -- Client timeouts and service startup must share a monotonic clock.
 service.client.now=0
 service.time=function()return clock end
 ExecuteInGameThreadWithDelay(33,tick)
 return service
end
