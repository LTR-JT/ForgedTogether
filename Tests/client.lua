local json=assert(loadfile('GitHub/BladesongModFramework/Framework/shared/BladesongFramework/json.lua'))()
local layout=assert(loadfile('MultiBlade/Source/MultiBlade/Scripts/layout.lua'))()
local Controller=assert(loadfile('MultiBlade/Source/MultiBlade/Scripts/multiplayer.lua'))()
local Client=assert(loadfile('ForgedTogether/Source/ForgedTogether/Scripts/client.lua'))(json,layout)
local function pose(x)return {x=x or 0,y=0,z=0,pitch=0,yaw=0,roll=0}end
local function fixture()
    local net={messages={},sent={},state=0}
    function net:connect()self.state=2 end
    function net:close()self.state=0 end
    function net:status()return self.state end
    function net:send(value)self.sent[#self.sent+1]=json.decode(json.encode(value))end
    function net:receive()return table.remove(self.messages,1)end
    local controller=Controller.new()
    local bridge={entries={{pose=pose()}},imports=0,applied=0,selectedIndex=1}
    function bridge:list()
        local result={};for _,entry in ipairs(self.entries)do result[#result+1]={local_id=controller:Track(entry).local_id,pose=layout.pose(entry.pose)}end;return result
    end
    function bridge:entry(handle)for _,entry in ipairs(self.entries)do if controller:Info(entry).local_id==handle then return entry end end;error('Unknown handle')end
    function bridge:pose(handle)return layout.pose(self:entry(handle).pose)end
    function bridge:applyPose(handle,value)self:entry(handle).pose=layout.pose(value);self.applied=self.applied+1 end
    function bridge:selected()return self:list()[self.selectedIndex].local_id end
    function bridge:cancelDrag()self.cancelled=true end
    function bridge:setConnected(value)self.connected=value end
    function bridge:status(value)self.message=value end
    function bridge:import(values,done,failed)
        self.imports=self.imports+1
        local function complete()
            for _,entry in ipairs(self.entries)do controller:Forget(entry)end
            self.entries={};for _,s in ipairs(values)do self.entries[#self.entries+1]={pose=layout.pose(s.pose)}end
            done(self:list())
        end
        if self.defer then self.complete=complete else complete()end
    end
    local client=Client.new{transport=net,controller=controller,bridge=bridge,status=function(message)bridge.uiMessage=message end}
    local settings={address='127.0.0.1',port=38766,role='join',name='Test',room='forge',token=string.rep('b',48),build=string.rep('a',64)}
    return client,net,bridge,controller,settings
end
local function serverSword(owner,x)return {id='sword-1',word='blank',revision=1,owner=owner or json.null,pose=pose(x)}end
local welcome={type='welcome',protocol=2,peer='peer-a',host='host-a',session='session-1'}
local c,n,b,control,settings=fixture()
c:start(settings,nil,0);n.messages={welcome,{type='snapshot',version=1,swords={serverSword()}}};c:tick(.1)
assert(b.imports==1 and c.bound and not control:CanEdit(b.entries[1]))
c:claim();local claim=n.sent[#n.sent];assert(claim.type=='claim'and claim.id=='sword-1')
local own=serverSword('peer-a');own.revision=2
n.messages={{type='sword',version=2,sword=own},{type='ack',seq=claim.seq,ok=true,id='sword-1',lease='lease-a',revision=2}};c:tick(.2)
assert(control:CanEdit(b.entries[1])and c.leases['sword-1']=='lease-a')
b.entries[1].pose=pose(42);c:tick(.4);local edit=n.sent[#n.sent]
assert(edit.type=='transform'and edit.revision==2 and edit.pose.x==42)
c:tick(.6);assert(n.sent[#n.sent].seq==edit.seq,'Only one edit per sword may be in flight')
own.pose=pose(42);own.revision=3
n.messages={{type='sword',version=3,sword=own},{type='ack',seq=edit.seq,ok=true,revision=3}};c:tick(.7)
assert(b.entries[1].pose.x==42,'Authoritative echo must not reset optimistic local movement')
b.entries[1].pose=pose(50);c:tick(.9);edit=n.sent[#n.sent]
n.messages={{type='ack',seq=edit.seq,ok=false,error='Stale edit'}};c:tick(1)
assert(b.cancelled and b.entries[1].pose.x==42 and n.sent[#n.sent].type=='snapshot')
n.messages={{type='sword',version=8,sword=own}};c:tick(1.1)
assert(c.version==3 and c.recovering,'A state gap must request a full snapshot')
n.messages={{type='snapshot',version=8,swords={own}}};c:tick(1.2);assert(c.version==8 and not c.recovering and b.imports==1)
c:disconnect();assert(not c.running and not b.connected and control:CanEdit(b.entries[1]))

-- Host seeding preserves existing local objects instead of downloading them again.
c,n,b,control,settings=fixture();settings.role='host';settings.host_key='private-host-key'
local seed=b:list();seed[1].word='blank'
c:start(settings,seed,0);n.messages={{type='welcome',protocol=2,peer='peer-a',host='peer-a',session='session-1'},{type='snapshot',version=0,swords={}}};c:tick(.1)
assert(n.sent[#n.sent].type=='seed'and n.sent[#n.sent].swords[1].local_id==nil,'Local handles must never be sent to peers')
n.messages={{type='snapshot',version=1,swords={serverSword()}}};c:tick(.2)
assert(b.imports==0 and c.handles['sword-1']==seed[1].local_id)
c:disconnect()

-- Late imports cannot bind a superseded generation or revive a disconnected room.
c,n,b,control,settings=fixture();b.defer=true;c:start(settings,nil,0)
n.messages={welcome,{type='snapshot',version=1,swords={serverSword()}}};c:tick(.1);assert(c.importing)
local changed=serverSword();changed.id='sword-2'
n.messages={{type='snapshot',version=2,swords={changed}}};c:tick(.2)
b.complete();assert(c.needImport and not c.bound);c:tick(.3);assert(b.imports==2)
c:disconnect();b.complete();assert(not c.running and not b.connected and not c.session)

c,n,b,control,settings=fixture();c:start(settings,nil,0)
n.messages={welcome,{type='snapshot',version=1,swords={serverSword(),serverSword()}}}
assert(not pcall(c.tick,c,.1),'Duplicate network identities must be rejected')
c:disconnect()
-- Release waits for the in-flight pose, flushes a newer local pose, then unlocks.
c,n,b,control,settings=fixture();c:start(settings,nil,0)
n.messages={welcome,{type='snapshot',version=1,swords={serverSword()}}};c:tick(.1)
c:claim();claim=n.sent[#n.sent];own=serverSword('peer-a');own.revision=2
n.messages={{type='sword',version=2,sword=own},{type='ack',seq=claim.seq,ok=true,lease='lease-a'}};c:tick(.2)
b.entries[1].pose=pose(10);c:tick(.4);edit=n.sent[#n.sent]
b.entries[1].pose=pose(20);c:release();assert(not control:CanEdit(b.entries[1]))
c:tick(.6);assert(n.sent[#n.sent].seq==edit.seq,'Release must not overtake an in-flight transform')
own.pose=pose(10);own.revision=3
n.messages={{type='sword',version=3,sword=own},{type='ack',seq=edit.seq,ok=true}};c:tick(.8)
edit=n.sent[#n.sent];assert(edit.type=='transform'and edit.pose.x==20)
own.pose=pose(20);own.revision=4
n.messages={{type='sword',version=4,sword=own},{type='ack',seq=edit.seq,ok=true}};c:tick(1)
local release=n.sent[#n.sent];assert(release.type=='release','Only unlock after the final pose is acknowledged')
own.owner=json.null;own.revision=5
n.messages={{type='sword',version=5,sword=own},{type='ack',seq=release.seq,ok=true}};c:tick(1.2)
assert(not c.leases['sword-1']and b.entries[1].pose.x==20)
c:leave();c:tick(1.4);assert(not c.running)

-- Drain a final relay error even if the native worker already observed EOF.
c,n,b,control,settings=fixture();c:start(settings,nil,0)
n.state=0;n.messages={{type='error',error='Room authentication failed'}};c:tick(.1)
assert(not c.running and b.message=='Room authentication failed'and b.uiMessage==b.message,'Relay errors must reach the visible session status')

-- A new session cannot reuse the prior room's geometry binding.
c,n,b,control,settings=fixture();c:start(settings,nil,0)
n.messages={welcome,{type='snapshot',version=1,swords={serverSword()}}};c:tick(.1);c:disconnect()
c:start(settings,nil,1);n.messages={welcome,{type='snapshot',version=1,swords={serverSword()}}};c:tick(1.1)
assert(b.imports==2 and c.handles['sword-1'],'Reconnect must bind fresh local handles')
c:disconnect()

print('Forged Together client tests passed: imports, locks, optimistic edits, CAS recovery, host seed and stale callback cancellation.')
