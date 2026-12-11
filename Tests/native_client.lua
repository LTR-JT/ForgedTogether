local root=assert(arg[1]);local port=assert(math.tointeger(arg[2]))
local json=assert(loadfile(root..'/GitHub/BladesongModFramework/Framework/shared/BladesongFramework/json.lua'))()
local transport=assert(loadfile(root..'/ForgedTogether/Source/ForgedTogether/Scripts/transport.lua'))(root..'/ForgedTogether/Source/ForgedTogether/Scripts/forged-together-transport.dll',json)
local function wait(fn)
    local deadline=os.clock()+8
    repeat local value=fn();if value then return value end until os.clock()>deadline
    error('Native transport fixture timed out, status='..transport:status())
end
transport:connect('127.0.0.1',port)
wait(function()local s=transport:status();assert(s>=0,'Connect failed: '..s);return s==2 end)
transport:send{type='hello',protocol=2,role='join',name='Native Lua peer',room='forge',token=string.rep('b',48),build=string.rep('a',64)}
local function message(kind,condition)
    return wait(function()local value=transport:receive();if value then assert(value.type~='error',value.error);if value.type==kind and(not condition or condition(value))then return value end end end)
end
local welcome=message('welcome');assert(welcome.peer~=welcome.host)
local snapshot=message('snapshot');local sword=assert(snapshot.swords[1])
transport:send{type='claim',seq=1,id=sword.id}
local claim=message('ack',function(v)return v.seq==1 end);assert(claim.ok and claim.lease)
transport:send{type='transform',seq=2,id=sword.id,lease=claim.lease,revision=claim.revision,pose={x=123,y=45,z=6,pitch=0,yaw=90,roll=0}}
assert(message('ack',function(v)return v.seq==2 end).ok)
transport:close();assert(transport:status()==0)
local probe=assert(package.loadlib(root..'/ForgedTogether/Source/ForgedTogether/Scripts/forged-together-transport.dll','ft_probe'))
assert(probe(0)==0 and probe('invalid')==0)
print('Native Lua TCP handshake, lock, transform, receive budget and disconnect passed.')
