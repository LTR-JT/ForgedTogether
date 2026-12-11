-- Authoritative session client. Network state contains scalar data only.
local json,layout=...
local M={}
local function id(value)return type(value)=='string'and #value>0 and #value<=128 and value:match('^[%w_:%-]+$')end
local function number(value)return type(value)=='number'and value%1==0 and value>=0 and value<=2147483647 end
local function same(a,b)
    for _,key in ipairs(layout.pose_fields)do if math.abs(a[key]-b[key])>.0001 then return false end end
    return true
end
local function word(value)return value=='blank'and value or assert(layout.word(value),'Invalid Magic Word.'):lower()end
local function sword(value)
    assert(type(value)=='table'and id(value.id)and number(value.revision),'Invalid server sword.')
    assert(value.word=='blank'or layout.word(value.word),'Invalid server Magic Word.')
    local owner=value.owner~=json.null and value.owner or nil
    assert(owner==nil or id(owner),'Invalid sword owner.')
    return {id=value.id,word=word(value.word),pose=assert(layout.pose(value.pose),'Invalid server pose.'),revision=value.revision,owner=owner}
end
local function generation(order,model)
    local parts={};for _,sid in ipairs(order)do parts[#parts+1]=sid..':'..model[sid].word end;return table.concat(parts,'|')
end
function M.new(options)
    local self={transport=options.transport,controller=options.controller,bridge=options.bridge,
        pending={},leases={},handles={},assignments={},model={},order={},seq=0,version=0}
    function self:status(message)
        self.bridge:status(message)
        if options.status then options.status(message)end
    end
    function self:disconnect(reason)
        self.importToken=(self.importToken or 0)+1
        self.peers={};if self.bridge.presence then self.bridge:presence({},nil,0)end
        self.running=false;self.closing=nil;self.releasing={};self.transport:close();self.controller:Configure(nil)
        self.bridge:setConnected(false);self.pending={};self.leases={};self.session=nil
        self:status(reason or 'Disconnected. Shared swords remain local until you leave the Forge.')
    end
    function self:request(message)
        assert(self.running and self.session,'Wait for the session handshake.')
        self.seq=self.seq+1;message.seq=self.seq
        self.pending[self.seq]={type=message.type,id=message.id,time=self.now}
        self.transport:send(message);return self.seq
    end
    function self:start(settings,seed,now)
        assert(not self.running,'Disconnect before joining another session.')
        assert(settings.role=='host'or settings.role=='join','Choose host or join.')
        assert(type(settings.token)=='string'and #settings.token>=24 and #settings.token<=128,'Use the guest token from the host invite.')
        assert(type(settings.room)=='string'and settings.room:match('^[%w_-]+$')and #settings.room<=32,'Invalid room.')
        assert(type(settings.build)=='string'and #settings.build==64 and settings.build:match('^[a-f0-9]+$'),'Unknown game build.')
        assert(type(settings.name)=='string'and #settings.name>0 and #settings.name<=32 and not settings.name:find('[%z\1-\31]'),'Use a player name up to 32 characters.')
        self.hello={type='hello',protocol=2,role=settings.role,room=settings.room,token=settings.token,
            host_key=settings.host_key,name=settings.name,build=settings.build}
        if seed then for _,value in ipairs(seed)do value.word=word(value.word)end end
        self.peers={};self.phase='lobby';self.lastCamera=nil
        self.closing=nil;self.releasing={};self.bound=nil;self.lastMove=nil;self.deferredSync=false;self.recovering=false
        self.name=settings.name;self.role=settings.role;self.seed=seed;self.seq=0;self.pending={};self.leases={};self.handles={};self.assignments={};self.model={};self.order={}
        self.version=0;self.session=nil;self.now=now;self.started=now;self.heartbeat=now;self.sentHello=false;self.seeded=false;self.needImport=false;self.importing=false
        self.transport:connect(settings.address,settings.port);self.running=true
        local ok,why=pcall(self.bridge.setConnected,self.bridge,true)
        if not ok then self.running=false;self.closing=nil;self.releasing={};self.transport:close();pcall(self.bridge.setConnected,self.bridge,false);error(why,0)end
        self:status('Connecting to Forged Together...')
    end
    function self:publish(seed)
        assert(not self.closing,'Wait for the session to disconnect.')
        assert(self.running and self.session and self.peer==self.host,'Only the host can publish the shared build.')
        assert(not self.importing,'Wait for the shared build to finish loading.')
        for _,value in ipairs(seed)do value.word=word(value.word)end
        self.seed=seed
        local values={};for _,s in ipairs(seed)do values[#values+1]={word=s.word,pose=assert(layout.pose(s.pose))}end
        self:request{type='seed',version=self.version,swords=values}
    end
    function self:bind(snapshot,locals)
        assert(#locals==#snapshot,'Shared sword count differs from local geometry.')
        self.handles={};self.assignments={}
        for i,s in ipairs(snapshot)do self.handles[s.id]=locals[i].local_id end
        self.bound=generation(self.order,self.model);self.needImport=false
        self:sync()
        self:status('Connected. Select a sword and choose Edit selected sword to acquire it.')
    end
    function self:sync()
        if self.needImport or self.importing then return end
        if self.bridge.busy and self.bridge:busy()then self.deferredSync=true;return end
        self.deferredSync=false
        for _,sid in ipairs(self.order)do
            local s=self.model[sid];local handle=self.handles[sid]
            if handle then
                local owner=s.owner or '__unowned__'
                if owner==self.peer and (not self.leases[sid]or self.releasing[sid]or self.closing)then owner='__pending__'end
                local previous=self.assignments[handle]
                if not previous or previous.id~=sid or previous.owner~=owner then
                    self.controller:Assign(handle,sid,owner);self.assignments[handle]={id=sid,owner=owner}
                end
                if s.owner~=self.peer then self.leases[sid]=nil;self.releasing[sid]=nil end
                if s.owner~=self.peer or not self.leases[sid]then self.bridge:applyPose(handle,s.pose)end
            end
        end
    end
    function self:onMessage(m)
        assert(type(m)=='table'and type(m.type)=='string','Invalid relay message.')
        if m.type=='error'or m.type=='closed'then return self:disconnect(tostring(m.error or m.reason or 'Session closed.'))end
        if m.type=='welcome'then
            assert(not self.session and m.protocol==2 and id(m.peer)and id(m.host)and id(m.session),'Invalid session handshake.')
            self.peer,self.host,self.session=m.peer,m.host,m.session
            self.controller:Configure{session_id=m.session,local_peer_id=m.peer,authority_peer_id=m.host,client_collision='query'}
            return
        end
        assert(self.session,'Relay sent state before a handshake.')
        if m.type=='peers'then
            assert(type(m.peers)=='table'and #m.peers<=8,'Invalid peer list.')
            local peers={}
            for _,p in ipairs(m.peers)do
                assert(id(p.id)and type(p.name)=='string'and #p.name<=32 and not p.name:find('[%z\1-\31]')and not peers[p.id],'Invalid participant.')
                peers[p.id]={id=p.id,name=p.name,ready=p.ready==true,camera=p.camera~=json.null and p.camera and assert(layout.pose(p.camera))or nil,seen=self.now}
            end
            self.peers=peers;self.phase=m.phase or self.phase;return
        end
        if m.type=='presence'then
            assert(id(m.peer),'Invalid camera peer.')
            local p=self.peers[m.peer]
            if p then p.camera=m.camera~=json.null and assert(layout.pose(m.camera),'Invalid camera pose.')or nil;p.seen=self.now end
            return
        end
        if m.type=='snapshot'then
            assert(number(m.version)and type(m.swords)=='table'and #m.swords<=math.min(128,layout.max_swords),'Invalid server build.')
            if m.version<self.version then return end
            local model,order,values={},{},{}
            for _,value in ipairs(m.swords)do local s=sword(value);assert(not model[s.id],'Duplicate server sword ID.');model[s.id]=s;order[#order+1]=s.id;values[#values+1]=s end
            self.model,self.order,self.version=model,order,m.version;self.recovering=false
            if #order==0 then
                if self.role=='host'and not self.seeded and self.seed then self.seeded=true;self:publish(self.seed)end
                return
            end
            local next_generation=generation(order,model)
            if self.seed and #self.seed==#values and not self.importing then
                local matches=true;for i,s in ipairs(values)do if self.seed[i].word~=s.word then matches=false end end
                if matches then local locals=self.seed;self.seed=nil;self:bind(values,locals);return end
            end
            self.needImport=self.bound~=next_generation
            if not self.needImport then self:sync()end
            return
        end
        if m.type=='sword'or m.type=='removed'then
            assert(number(m.version),'Invalid state revision.')
            if m.version<=self.version then return end
            if m.version~=self.version+1 then
                if not self.recovering then self.recovering=true;self:request{type='snapshot'}end
                return
            end
            if m.type=='removed'then
                self:request{type='snapshot'};self.recovering=true;return
            end
            local s=sword(m.sword);assert(self.model[s.id],'Server changed an unknown sword.')
            self.model[s.id]=s;self.version=m.version;self:sync();return
        end
        if m.type=='ack'then
            assert(number(m.seq)and type(m.ok)=='boolean','Invalid request reply.')
            local request=self.pending[m.seq];if not request then return end
            self.pending[m.seq]=nil
            if not m.ok then
                if request.type=='seed'then self.seed=nil end
                if request.id and self.handles[request.id]then
                    self.bridge:cancelDrag();self.bridge:applyPose(self.handles[request.id],self.model[request.id].pose)
                end
                self.releasing[request.id or '']=nil
                self:status(tostring(m.error or 'The session rejected the edit.'))
                if request.type=='transform'then self.leases[request.id]=nil;self:sync();self:request{type='snapshot'}end
            elseif request.type=='claim'then
                assert(id(m.lease),'Invalid edit lease.');self.leases[request.id]=m.lease;self:sync()
                self:status('Sword acquired. Use Move / rotate to place it.')
            elseif request.type=='release'then self.releasing[request.id]=nil;self.leases[request.id]=nil;self:sync();self:status('Sword released for another player.')end
            return
        end
        error('Unknown relay message.')
    end
    function self:selected()
        local handle=self.bridge:selected()
        for sid,local_id in pairs(self.handles)do if local_id==handle then return sid end end
        error('Wait for the shared build to load.')
    end
    function self:claim()
        assert(not self.closing,'Wait for the session to disconnect.')
        local sid=self:selected();self:request{type='claim',id=sid}
    end
    function self:release()
        assert(not self.closing,'Wait for the session to disconnect.')
        local sid=self:selected();assert(self.leases[sid],'You do not own the selected sword.')
        self.bridge:cancelDrag();self.releasing[sid]=true;self:sync()
        self:status('Saving the final position before releasing this sword...')
    end
    function self:leave()
        if not self.running or not self.session or self.needImport or self.importing then return self:disconnect()end
        if self.closing then return end
        self.bridge:cancelDrag();self.closing=self.now+3;self:sync()
        self:status('Saving final positions before disconnecting...')
    end
    function self:flush()
        for sid,lease in pairs(self.leases)do
            local s=self.model[sid];local busy=false
            for _,p in pairs(self.pending)do if p.id==sid then busy=true end end
            if s and s.owner==self.peer and self.handles[sid]and not busy then
                local pose=assert(layout.pose(self.bridge:pose(self.handles[sid])))
                if not same(pose,s.pose)then
                    self:request{type='transform',id=sid,lease=lease,revision=s.revision,pose=pose}
                elseif self.releasing[sid]or self.closing then
                    self:request{type='release',id=sid,lease=lease}
                end
            end
        end
        if self.closing and not next(self.leases)and not next(self.pending)then
            self:disconnect('Disconnected. Final shared positions were saved to the session.')
        end
    end
    function self:tick(now)
        if not self.running then return end
        self.now=now
        local status=self.transport:status()
        if not self.session and now-self.started>8 then return self:disconnect('Relay handshake timed out.')end
        if status==2 and not self.sentHello then self.transport:send(self.hello);self.hello=nil;self.sentHello=true end
        for _=1,8 do local m=self.transport:receive();if not m then break end;self:onMessage(m);if not self.running then return end end
        -- The worker can receive the relay's last error/closed frame before
        -- reporting EOF. Drain buffered frames before losing that explanation.
        if status<=0 then
            if self.transport.hasPending and self.transport:hasPending()then return end
            return self:disconnect('Relay disconnected. Your local swords are preserved.')
        end
        if not self.session then return end
        if self.closing and now>=self.closing then
            return self:disconnect('Disconnected before all final edits were acknowledged. Your local swords are preserved.')
        end
        if now-self.heartbeat>=3 then self.heartbeat=now;self:request{type='heartbeat'}end
        for _,p in pairs(self.pending)do if now-p.time>10 then return self:disconnect('Relay stopped acknowledging edits.')end end
        if not self.closing and self.needImport and not self.importing and #self.order>0 and not(self.bridge.busy and self.bridge:busy())then
            local values={};for _,sid in ipairs(self.order)do values[#values+1]=self.model[sid]end
            self.importing=true;self.importToken=(self.importToken or 0)+1;local importToken=self.importToken
            local wanted_generation=generation(self.order,self.model)
            local session=self.session
            self.bridge:import(values,function(locals)
                if self.session~=session or self.importToken~=importToken then return end
                self.importing=false
                if generation(self.order,self.model)~=wanted_generation then self.needImport=true;return end
                self:bind(values,locals)
            end,function(why)if self.session==session and self.importToken==importToken then self:disconnect('Shared build could not load: '..tostring(why))end end)
        end
        if self.bridge.presence then self.bridge:presence(self.peers,self.peer,now)end
        if self.bridge.camera and not self.closing and now-(self.lastCamera or -1)>=.2 then
            self.lastCamera=now
            local camera=self.bridge:camera()
            if camera or self.hadCamera then self:request{type='presence',camera=camera or json.null}end
            self.hadCamera=camera~=nil
        end
        if self.closing and not next(self.leases)and not next(self.pending)then return self:disconnect('Disconnected. Final shared positions were saved to the session.')end
        if self.deferredSync then self:sync()end
        if self.bridge.busy and self.bridge:busy()then return end
        if self.needImport or self.importing or now-(self.lastMove or 0)<.1 then return end
        self.lastMove=now
        self:flush()
    end
    return self
end
return M
