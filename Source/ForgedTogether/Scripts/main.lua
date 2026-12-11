local scripts=assert(debug.getinfo(1,'S').source:match('^@(.*[\\/])'))
local root=scripts..'../../shared/BladesongFramework/'
local ok,F=pcall(function()return assert(loadfile(root..'api.lua'))(root)end)
if not ok then print('[Forged Together] Bladesong Mod Framework is required.\n');return end
F.Ready(function()
 local bound,why=F.BindMod('ForgedTogether');if not bound then print('[Forged Together] '..tostring(why)..'\n');return end
 local compatible,reason=F.CheckGameCompatibility('ForgedTogether')
 if not compatible then print('[Forged Together] '..reason..'; networking stays inactive.\n');return end
 local json=assert(loadfile(root..'json.lua'))()
 local wire=assert(loadfile(scripts..'wire.lua'))()
 _G.ForgedTogetherService=assert(loadfile(scripts..'service.lua'))(){scripts=scripts,json=json,layout=wire,framework=F,now=assert(F.GetGameService('game.clock'))}
 print('[Forged Together] Alpha 5 ready independently. Open Creative / Forged Together. ForgeExpanded integration is optional.\n')
end)
