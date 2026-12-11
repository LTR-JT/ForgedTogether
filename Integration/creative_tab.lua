-- Optional independent Forged Together Creative folder extension.
local scripts=assert(debug.getinfo(1,'S').source:match('^@(.*[\\/])'))
local mods=scripts..'../../'
return function(tabs,host)
 local enabled=io.open(mods..'ForgedTogether/enabled.txt','rb');if not enabled then return end;enabled:close()
 local order=io.open(mods..'mods.txt','rb')
 if order then local value=order:read('*a');order:close();if ('\n'..value..'\n'):match('\n%s*ForgedTogether%s*:%s*0[%s;]')then return end end
 local file=io.open(mods..'ForgedTogether/Scripts/lobby_tab.lua','rb');if not file then return end;file:close()
 local json=assert(loadfile(mods..'shared/BladesongFramework/json.lua'))()
 assert(loadfile(mods..'ForgedTogether/Scripts/lobby_tab.lua'))()(tabs,host,json)
end
