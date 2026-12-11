local json=assert(loadfile('GitHub/BladesongModFramework/Framework/shared/BladesongFramework/json.lua'))()
local registered,reads={},{}
local env=setmetatable({},{__index=_G})
env.io={open=function(path)
 assert(not path:find('MultiBlade',1,true),'Forged Together tab cannot depend on ForgeExpanded files');reads[#reads+1]=path
 return {close=function()end,read=function()return 'MultiBlade : 0\nForgedTogether : 1\n'end}
end}
env.loadfile=function(path)
 if path:match('json.lua$')then return function()return json end end
 assert(path:match('ForgedTogether/Scripts/lobby_tab.lua$'))
 return function()return function(tabs,host,cached)assert(cached==json);tabs.register{id='forged_together'}end end
end
assert(loadfile('ForgedTogether/Integration/creative_tab.lua','t',env))()({register=function(v)registered[#registered+1]=v end},{})
assert(#registered==1 and registered[1].id=='forged_together')
print('PASS: independent Creative lobby folder registration with ForgeExpanded disabled and no ForgeExpanded file access')
