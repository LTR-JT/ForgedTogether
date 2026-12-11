local Presence=assert(loadfile('ForgedTogether/Source/ForgedTogether/Scripts/presence.lua'))()
local model=Presence.new()
local function pose(x,yaw)return {x=x,y=0,z=0,pitch=0,yaw=yaw or 0,roll=0}end
local peers={me={name='Me',camera=pose(0),seen=0},other={name='Guest',camera=pose(10,179),seen=0}}
local list=model:update(peers,'me',0);assert(#list==1 and list[1].name=='Guest'and list[1].pose.x==10)
peers.other.camera=pose(20,-179);peers.other.seen=.1;list=model:update(peers,'me',.1)
assert(list[1].pose.x>10 and list[1].pose.x<20 and list[1].pose.yaw>179,'Camera interpolation must take the short rotation path')
assert(#model:update(peers,'me',4)==0 and not next(model.poses),'Stale cameras disappear')
peers.other.seen=5;model:update(peers,'me',5);peers.other=nil;model:update(peers,'me',5.1);assert(not next(model.poses),'Disconnected cameras disappear')
local lines,anchor=Presence.camera_lines({X=0,Y=0,Z=0},{X=1,Y=0,Z=0},{X=0,Y=1,Z=0},{X=0,Y=0,Z=1},10)
assert(#lines==21 and anchor.Z==12)
print('PASS: remote camera interpolation, shortest rotation, own-camera hiding, stale/disconnected cleanup and wireframe geometry')
