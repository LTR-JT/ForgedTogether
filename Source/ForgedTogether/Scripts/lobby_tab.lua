-- Creative library folder tab. Session data/commands are scalar JSON only.
local scripts=assert(debug.getinfo(1,'S').source:match('^@(.*[\\/])'))
return function(tabs,host,cached_json)
 local root=scripts..'../../shared/BladesongFramework/'
 local json=cached_json or assert(loadfile(root..'json.lua'))()
 local function view()
  local raw=ModRef:GetSharedVariable('ForgedTogether:state')
  if type(raw)=='string'and #raw>0 and #raw<=16384 then local ok,value=pcall(json.decode,raw);if ok then return value end end
  return {message='Waiting for the Forged Together service...',peers={}}
 end
 local function command(c)
  local pending=ModRef:GetSharedVariable('ForgedTogether:command');assert(type(pending)~='string'or #pending==0,'Wait for the previous lobby action.')
  ModRef:SetSharedVariable('ForgedTogether:command',json.encode(c))
 end
 tabs.register{id='forged_together',label='Forged Together',order=20,on_select=function(state)
  host.show_forge_page(state,'Forged Together','Host a private lobby, gather your players, then enter the Forge together.','Enter Forge')
  local page=state.folder_page
  local columns=host.new(state,'HorizontalBox');page:AddChild(columns);columns.Slot:SetSize({Value=1,SizeRule=1})
  local function column(title,width)
   local size=host.new(state,'SizeBox');if width then size:SetWidthOverride(width)end;columns:AddChild(size);size.Slot:SetSize({Value=1,SizeRule=1});size.Slot:SetPadding({Left=20,Top=20,Right=28,Bottom=16})
   local scroll=host.new(state,'ScrollBox');size:SetContent(scroll)
   local body=host.new(state,'VerticalBox');scroll:AddChild(body);host.label(state,body,title);return body
  end
  local controls=column('LOBBY',900);local participants=column('PLAYERS',900);local library=column('STARTING SWORD',1600)
  local function input(parent,hint,value)
   local w=host.new(state,'EditableTextBox');w:SetHintText(host.to_text(hint));w:SetText(host.to_text(value or ''));host.inset(state,parent,w);return w
  end
  local name=input(controls,'Player name',state.ft_name or 'Player')
  local invite=input(controls,'Paste guest invite',state.ft_invite)
  local message=host.label(state,controls,'')
  local inviteDisplay=input(controls,'Your guest invite','');inviteDisplay:SetIsReadOnly(true)
  host.label(state,controls,'Run ForgedTogether/Start Host LAN.cmd on the host PC first. Share only the guest invite. The same game build and mod version are required.')
  local function settings(c)
   state.ft_name=host.text(name:GetText());state.ft_invite=host.text(invite:GetText())
   c.name=state.ft_name;c.invite=state.ft_invite;command(c)
  end
  local hostButton=host.button(state,controls,'Create lobby',function()settings{type='host'}end)
  local joinButton=host.button(state,controls,'Join lobby',function()settings{type='join'}end)
  local ready=host.button(state,controls,'Ready / not ready',function()
   local v=view();local current=false;for _,p in ipairs(v.peers or {})do if p.id==v.local_peer then current=p.ready end end
   command{type='ready',ready=not current}
  end)
  local start=host.button(state,controls,'Start Forge (host)',function()command{type='start'}end)
  host.button(state,controls,'Leave lobby',function()command{type='leave'}end)
  local enter=host.button(state,controls,'Enter Forge',function()
   local v=view();assert(v.connected and v.phase=='forge','The host must start the Forge first.')
   local selected=state.ft_piece;local found=false
   for _,item in ipairs(host.snapshot(state))do if item.piece==selected then found=true end end
   assert(found,'Choose a current library sword first. Its saved library entry is kept.')
   local _,_,gm=host.context(state);gm:EnterForgeMode(selected)
  end)
  host.label(state,controls,'The connection stays open when you return here from the Forge. Use Leave lobby when finished.')
  local roster=host.label(state,participants,'No players connected.')
  local phase=host.label(state,participants,'')
  host.label(state,library,'Choose a local sword to enter the Forge. Forged Together provides the lobby and named camera presence by itself. Optional ForgeExpanded integration enables shared sword builds; without it each player keeps their own local sword.')
  local scroll=host.new(state,'ScrollBox');library:AddChild(scroll);scroll.Slot:SetSize({Value=1,SizeRule=1})
  local grid=host.grid(state,scroll,{initial_columns=3,max_columns=4})
  local cards={};local items=host.snapshot(state)
  for i,item in ipairs(items)do
   local piece=item.piece;local card
   card=host.card(state,grid.panel,piece,state.ft_piece==piece,function()
    state.ft_piece=piece;for _,entry in ipairs(cards)do entry.card.set_selected(entry.piece==piece)end
   end)
   cards[#cards+1]={card=card,piece=piece};grid.place(card.widget,i)
  end
  local previousInvite
  local function refresh()
   if state.folder_page~=page then return end
   local v=view();message:SetText(host.to_text(v.message or ''))
   phase:SetText(host.to_text(v.connected and (v.phase=='forge'and 'Forge open — choose Enter Forge' or 'Waiting in lobby')or 'Not connected'))
   if v.invite and v.invite~=previousInvite then inviteDisplay:SetText(host.to_text(v.invite));previousInvite=v.invite end
   local names={};for _,p in ipairs(v.peers or {})do names[#names+1]=p.name..(p.host and '  • Host'or(p.ready and '  • Ready'or '  • Not ready'))end
   roster:SetText(host.to_text(#names>0 and table.concat(names,'\n\n')or 'No players connected.'))
   hostButton:SetIsEnabled(not v.running);joinButton:SetIsEnabled(not v.running);ready:SetIsEnabled(v.connected==true)
   start:SetIsEnabled(v.connected==true and v.host==true and v.phase~='forge');enter:SetIsEnabled(v.connected==true and v.phase=='forge'and state.ft_piece~=nil)
   host.schedule(250,refresh)
  end
  refresh()
 end}
end
