-- Reuse simple hit-test-invisible UMG strokes projected from world space.
local M={}
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
function M.viewport_point(pixel,scale)
    if not pixel or not finite(pixel.X) or not finite(pixel.Y) or not finite(scale) or scale<=0 then return nil end
    return {X=pixel.X/scale,Y=pixel.Y/scale}
end
function M.new(parent,make,host)
    local root=make('CanvasPanel');root:SetVisibility(3)
    if host then
        host.WidgetTree.RootWidget=root
        host:SetVisibility(3)
        host:SetAnchorsInViewport({Minimum={X=0,Y=0},Maximum={X=0,Y=0}})
        host:SetAlignmentInViewport({X=0,Y=0})
        host:SetPositionInViewport({X=0,Y=0},false)
        host:AddToViewport(200)
    else
        local slot=parent:AddChildToCanvas(root)
        slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
        slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0});slot:SetZOrder(200)
    end
    local pool={};local last={}
    local self={root=root};local previous_parts,previous_selected
    local width,height
    function self:resize(size)
        if host and (width~=size.X or height~=size.Y) then
            host:SetDesiredSizeInViewport(size);width,height=size.X,size.Y
        end
    end
    function self:paint(parts,selected)
        if parts==previous_parts and selected==previous_selected then return end
        previous_parts,previous_selected=parts,selected
        for i,part in ipairs(parts)do
            local item=pool[i]
            if not item then
                local w=make('Border');w:SetVisibility(3);w:SetPadding({Left=0,Top=0,Right=0,Bottom=0})
                w:SetRenderTransformPivot({X=0,Y=.5})
                item={widget=w,slot=root:AddChildToCanvas(w)};pool[i]=item
            end
            local dx,dy=part.b.X-part.a.X,part.b.Y-part.a.Y
            local width=math.sqrt(dx*dx+dy*dy)
            local color=part.handle and part.handle.id==selected and {R=1,G=.95,B=.5,A=1}or part.color
            local signature=table.concat({part.a.X,part.a.Y,width,dx,dy,color.R,color.G,color.B,part.thickness},':')
            if last[i]~=signature then
                item.slot:SetPosition({X=part.a.X,Y=part.a.Y-part.thickness/2})
                item.slot:SetSize({X=width,Y=part.thickness})
                item.widget:SetRenderTransformAngle(math.atan(dy,dx)*180/math.pi)
                item.widget:SetBrushColor(color);last[i]=signature
            end
            item.widget:SetVisibility(3)
        end
        for i=#parts+1,#pool do pool[i].widget:SetVisibility(1);last[i]=nil end
    end
    function self:remove()if host then host:RemoveFromParent()else root:RemoveFromParent()end;pool={};last={}end
    return self
end
return M
