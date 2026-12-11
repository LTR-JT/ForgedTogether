-- Hit-test-invisible viewport camera markers; never spawn physics objects.
local model,overlay=...
local M={}
function M.new(o)
 local surface=overlay.new(nil,o.make,o.host)
 local smoother=model.new();local labels={};local self={}
 function self:update(peers,local_peer,now)
  local view,scale=o.viewport();surface:resize(assert(overlay.viewport_point(view,scale)))
  local function project(world)
   local pixel=o.project(world);return pixel and overlay.viewport_point(pixel,scale)
  end
  local parts,keep={},{}
  for _,peer in ipairs(smoother:update(peers,local_peer,now))do
   local center,forward,right,up=o.frame(peer.pose)
   local size=math.max(5,math.min(18,o.distance(center)*.025))
   local lines,anchor=model.camera_lines(center,forward,right,up,size)
   local left,rightEdge,top
   for _,line in ipairs(lines)do
    local a,b=project(line[1]),project(line[2]);if a and b then
     parts[#parts+1]={a=a,b=b,thickness=2,color=peer.color}
     local low,high=math.min(a.X,b.X),math.max(a.X,b.X)
     left=left and math.min(left,low)or low;rightEdge=rightEdge and math.max(rightEdge,high)or high
     local y=math.min(a.Y,b.Y);top=top and math.min(top,y)or y
    end
   end
   local position=top and {X=(left+rightEdge)*.5,Y=top}or project(anchor)
   if position and position.X>=0 and position.Y>=0 and position.X<=view.X/scale and position.Y<=view.Y/scale then
    keep[peer.id]=true;local label=labels[peer.id]
    if not label then
     local widget=o.make('TextBlock');widget:SetVisibility(3);widget:SetFont(o.font);widget:SetText(o.text(peer.name))
     local slot=surface.root:AddChildToCanvas(widget);slot:SetAutoSize(true);slot:SetAlignment({X=.5,Y=1})
     label={widget=widget,slot=slot,name=peer.name};labels[peer.id]=label
    end
    if label.name~=peer.name then label.widget:SetText(o.text(peer.name));label.name=peer.name end
    label.widget:SetColorAndOpacity({SpecifiedColor=peer.color,ColorUseRule=0});label.slot:SetPosition({X=position.X,Y=position.Y-8});label.widget:SetVisibility(3)
   end
  end
  surface:paint(parts)
  for id,label in pairs(labels)do if not keep[id]then label.widget:RemoveFromParent();labels[id]=nil end end
 end
 function self:remove()surface:remove();labels={}end
 return self
end
return M
