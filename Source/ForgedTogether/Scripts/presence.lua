-- Interpolated remote camera poses and camera-shaped wireframe geometry.
local M={}
local fields={'x','y','z','pitch','yaw','roll'}
local palette={{R=.4,G=.8,B=1,A=1},{R=1,G=.65,B=.3,A=1},{R=.65,G=1,B=.5,A=1},{R=.9,G=.55,B=1,A=1}}
function M.new()
 local self={poses={}}
 function self:update(peers,local_peer,now)
  local result,keep={},{}
  for id,peer in pairs(peers)do
   if id~=local_peer and peer.camera and now-peer.seen<=3 then
    keep[id]=true;local entry=self.poses[id]
    if not entry then entry={pose={},time=now};for _,k in ipairs(fields)do entry.pose[k]=peer.camera[k]end;self.poses[id]=entry end
    local dt=math.max(0,now-entry.time);entry.time=now;local t=1-math.exp(-dt*14)
    local distance=0;for _,k in ipairs({'x','y','z'})do distance=distance+(entry.pose[k]-peer.camera[k])^2 end
    if distance>1000^2 then t=1 end
    for i,k in ipairs(fields)do local delta=peer.camera[k]-entry.pose[k];if i>3 then delta=(delta+180)%360-180 end;entry.pose[k]=entry.pose[k]+delta*t end
    local hash=0;for i=1,#id do hash=hash+id:byte(i)end
    result[#result+1]={id=id,name=peer.name,pose=entry.pose,color=palette[hash%#palette+1]}
   end
  end
  for id in pairs(self.poses)do if not keep[id]then self.poses[id]=nil end end
  return result
 end
 return self
end
function M.camera_lines(center,forward,right,up,size)
 local function p(f,r,u)return {X=center.X+size*(forward.X*f+right.X*r+up.X*u),Y=center.Y+size*(forward.Y*f+right.Y*r+up.Y*u),Z=center.Z+size*(forward.Z*f+right.Z*r+up.Z*u)}end
 local back={p(-.7,-.6,-.4),p(-.7,.6,-.4),p(-.7,.6,.4),p(-.7,-.6,.4)}
 local front={p(.5,-.6,-.4),p(.5,.6,-.4),p(.5,.6,.4),p(.5,-.6,.4)}
 local lens={p(1.2,-1,-.65),p(1.2,1,-.65),p(1.2,1,.65),p(1.2,-1,.65)}
 local lines={}
 for i=1,4 do local j=i%4+1;lines[#lines+1]={back[i],back[j]};lines[#lines+1]={front[i],front[j]};lines[#lines+1]={back[i],front[i]};lines[#lines+1]={front[i],lens[i]};lines[#lines+1]={lens[i],lens[j]}end
 lines[#lines+1]={p(.5,0,0),p(2.3,0,0)}
 return lines,p(0,0,1.2)
end
return M
