local model=assert(loadfile('ForgedTogether/Source/ForgedTogether/Scripts/presence.lua'))()
local painted,tag,removed
local root={}
function root:AddChildToCanvas(widget)
 local slot={};function slot:SetAutoSize()end;function slot:SetAlignment()end;function slot:SetPosition(value)self.position=value;tag=value end
 return slot
end
local overlay={viewport_point=function(pixel,scale)return {X=pixel.X/scale,Y=pixel.Y/scale}end}
function overlay.new()return {root=root,resize=function()end,paint=function(_,parts)painted=parts end,remove=function()removed=true end}end
local function make()
 local w={};for _,method in ipairs({'SetVisibility','SetFont','SetText','SetColorAndOpacity'})do w[method]=function()end end
 function w:RemoveFromParent()self.removed=true end
 return w
end
local renderer=assert(loadfile('ForgedTogether/Source/ForgedTogether/Scripts/presence_overlay.lua'))(model,overlay).new{
 host={},make=make,font={},text=function(s)return s end,viewport=function()return {X=800,Y=600},1 end,
 project=function(p)return {X=100+p.X,Y=200-p.Z*2}end,distance=function()return 100 end,
 frame=function()return {X=0,Y=0,Z=0},{X=1,Y=0,Z=0},{X=0,Y=1,Z=0},{X=0,Y=0,Z=1}end}
renderer:update({guest={name='Guest',seen=0,camera={x=0,y=0,z=0,pitch=0,yaw=0,roll=0}}},'me',0)
assert(#painted==21 and tag)
for _,part in ipairs(painted)do assert(tag.Y<math.min(part.a.Y,part.b.Y),'Name must be above every projected stroke regardless of camera orientation')end
renderer:update({},'me',1);assert(#painted==0)
renderer:remove();assert(removed)
print('PASS: remote marker projection, name above the complete outline, missing-peer cleanup and viewport removal')
