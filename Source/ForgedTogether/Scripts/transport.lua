-- This module performs no UObject calls. Socket I/O stays on a native worker.
local path,json=...
    assert(_VERSION=='Lua 5.4','Forged Together requires UE4SS Lua 5.4.')
    local native={}
    for _,name in ipairs({'probe','connect','status','close','begin','append','commit','poll','byte','drop'})do
        native[name]=assert(package.loadlib(path,'ft_'..name))
    end
    assert(native.probe(0x465431)==1,'Forged Together transport ABI check failed.')
    local self={}
    function self:connect(address,port)
        assert(type(address)=='string'and address:match('^%d+%.%d+%.%d+%.%d+$')and #address<=15,'Use an IPv4 address.')
        assert(math.type(port)=='integer'and port>=1024 and port<=65535,'Invalid relay port.')
        self:close();local wire=address..':'..port
        assert(native.connect(#wire,wire:byte(1,#wire))==1,'Could not start the connection.')
    end
    function self:send(message)
        local wire=json.encode(message);assert(#wire>0 and #wire<=65536,'Network message size limit.')
        assert(native.begin()==1,'Relay is not connected.')
        for i=1,#wire,256 do
            local n=math.min(256,#wire-i+1)
            assert(native.append(n,wire:byte(i,i+n-1))==1,'Network send buffer is full.')
        end
        assert(native.commit()==1,'Network send queue is full.')
    end
    function self:receive()
        if not self.bytes then
            local length=native.poll();if length==0 then return end
            assert(length>0 and length<=65536,'Invalid network frame.')
            self.bytes={};self.length=length;self.offset=0
        end
        local last=math.min(self.length,self.offset+2048)
        for index=self.offset,last-1 do local byte=native.byte(index);assert(byte>=0 and byte<=255,'Network buffer expired.');self.bytes[#self.bytes+1]=string.char(byte)end
        self.offset=last
        if last<self.length then return end
        local wire=table.concat(self.bytes);self.bytes=nil;native.drop()
        local value=json.decode(wire);assert(type(value)=='table','Invalid server message.');return value
    end
    function self:hasPending()return self.bytes~=nil or native.poll()>0 end
    function self:status()return native.status()end
    function self:close()self.bytes=nil;native.close()end
return self
