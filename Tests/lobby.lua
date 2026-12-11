local json=assert(loadfile('GitHub/BladesongModFramework/Framework/shared/BladesongFramework/json.lua'))()
local state={};local scheduled,buttons={},{}
local shared={['ForgedTogether:state']=json.encode({connected=true,running=true,host=true,local_peer='host',phase='lobby',peers={{id='host',name='Host',ready=false,host=true}},message='Connected'})}
local env=setmetatable({ModRef={GetSharedVariable=function(_,key)return shared[key]end,SetSharedVariable=function(_,key,value)shared[key]=value end}},{__index=_G})
env.loadfile=function()error('The lobby must reuse its loaded JSON dependency instead of extending nested Windows paths')end
local mount=assert(loadfile('ForgedTogether/Source/ForgedTogether/Scripts/lobby_tab.lua','t',env))()
local function w()
 local widget={Slot={}}
 for _,name in ipairs({'SetSize','SetPadding'})do widget.Slot[name]=function()end end
 for _,name in ipairs({'SetWidthOverride','SetContent','SetHintText','SetIsReadOnly'})do widget[name]=function()end end
 function widget:SetText(v)self.value=v end
 function widget:GetText()return self.value end
 function widget:SetIsEnabled(v)self.enabled=v end
 function widget:AddChild(child)return child.Slot end
 return widget
end
local entered
local host={new=function()return w()end,to_text=function(v)return v end,text=function(v)return v end}
function host.show_forge_page(s)s.folder_page=w()end
function host.label(_,_,text)local item=w();item:SetText(text);return item end
function host.inset()end
function host.button(_,_,caption,callback)local button=w();button.run=callback;buttons[caption]=button;return button end
function host.schedule(_,callback)scheduled[#scheduled+1]=callback end
function host.snapshot()return {{piece='local-sword'}}end
function host.context()return nil,nil,{EnterForgeMode=function(_,piece)entered=piece end}end
function host.card(_,_,piece,_,callback)return {widget=w(),set_selected=function()end,choose=callback}end
local choose
local card=host.card;host.card=function(...)local result=card(...);choose=result.choose;return result end
function host.grid()return {panel=w(),place=function()end}end
local tab;mount({register=function(value)tab=value end},host,json)
assert(tab.id=='forged_together');tab.on_select(state)
assert(not buttons['Create lobby'].enabled and not buttons['Enter Forge'].enabled)
buttons['Ready / not ready'].run();assert(json.decode(shared['ForgedTogether:command']).ready==true)
shared['ForgedTogether:command']='';buttons['Start Forge (host)'].run();assert(json.decode(shared['ForgedTogether:command']).type=='start')
shared['ForgedTogether:state']=json.encode({connected=true,running=true,host=true,phase='forge',peers={}})
choose();table.remove(scheduled,1)();assert(buttons['Enter Forge'].enabled)
buttons['Enter Forge'].run();assert(entered=='local-sword')
local before=#scheduled;state.folder_page=nil;table.remove(scheduled,1)();assert(#scheduled==before-1,'Lobby refresh must stop when its folder closes')
print('PASS: Creative lobby registration, readiness, host start, guarded Forge launch and scoped refresh cleanup')
