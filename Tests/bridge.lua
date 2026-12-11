local layout=assert(loadfile('MultiBlade/Source/MultiBlade/Scripts/layout.lua'))()
local Bridge=assert(loadfile('MultiBlade/Source/MultiBlade/Scripts/network_bridge.lua'))(layout)
local Controller=assert(loadfile('MultiBlade/Source/MultiBlade/Scripts/multiplayer.lua'))()
local function pose(x)return {x=x or 0,y=0,z=0,pitch=0,yaw=0,roll=0}end
local first,second={placement=pose()},{placement=pose(50)}
local original_plane={origin={X=0,Y=0,Z=0},normal={X=0,Y=0,Z=1}}
local s={entries={first,second},active=first,multiplayer=Controller.new(),plane_lock=original_plane}
local paused,restored,moves,stops=0,0,0,0
local pending,loaded,cancelled
local bridge=Bridge.new(s,{
    pose=function(record)return layout.pose(record.placement)end,
    arrange=function()moves=moves+1 end,
    stop=function()stops=stops+1 end,
    status=function(value)s.status=value end,
    share=function(done)done({'one-two-three','blank'})end,
    load=function(words,replace,done,failed)pending={done=done,failed=failed};loaded={words=words,replace=replace};s.job={}end,
    cancel=function()cancelled=true;s.job=nil end,
    planeCaption=function()end,
    pause=function()paused=paused+1;return function()restored=restored+1 end end,
})
bridge:setConnected(false);assert(s.plane_lock==original_plane,'Closing an unused adapter cannot change single-player plane lock')
bridge:setConnected(true);assert(paused==1 and not s.plane_lock and s.network_connected)
local listed=bridge:list();assert(#listed==2 and listed[1].local_id~=listed[2].local_id)
listed[1].pose.x=999;assert(first.placement.x==0,'Bridge snapshots must be detached')
bridge:applyPose(listed[1].local_id,pose());assert(moves==0,'Stationary replication must not reapply transforms')
bridge:applyPose(listed[2].local_id,pose(75));assert(moves==1 and second.placement.x==75)
bridge:setConnected(false);assert(restored==1 and not s.network_connected and not s.plane_lock,'Do not reapply the old plane to a moved shared build')
bridge:setConnected(true);bridge:setConnected(false);assert(paused==2 and restored==2)
local exported;bridge:export(function(value)exported=value end)
assert(exported[1].word=='one-two-three'and exported[1].local_id==listed[1].local_id)
bridge:setConnected(true)
local done=false
bridge:import({{word='blank',pose=pose(10)}},function(value)done=#value==2 end,function()error('Unexpected failure')end)
assert(s.network_importing and loaded.replace.layout=='custom'and loaded.replace.placements[1].x==10)
s.job=nil;pending.done();assert(done and not s.network_importing)
bridge:import({{word='blank',pose=pose(10)}},function()end,function()end)
bridge:setConnected(false);assert(cancelled and not s.network_importing and restored==3)
assert(stops>0)
print('Forged Together game bridge tests passed: detached handles, unchanged poses, pause restoration, plane lock and import cancellation.')
