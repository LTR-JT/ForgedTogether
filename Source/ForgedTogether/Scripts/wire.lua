-- Forged Together's own bounded wire format; no ForgeExpanded modules required.
local M={max_swords=128,pose_fields={'x','y','z','pitch','yaw','roll'}}
function M.pose(value)
 if type(value)~='table'then return end
 local result={}
 for i,k in ipairs(M.pose_fields)do local n=value[k];if type(n)~='number'or n~=n or math.abs(n)>(i<=3 and 10000 or 360)then return end;result[k]=n end
 return result
end
function M.word(value)
 if type(value)~='string'or #value>160 then return end
 return value:match('^%s*([A-Za-z]+%-[A-Za-z]+%-[A-Za-z]+)%s*$')
end
return M
