require "VSC/Math"
VSC.FlightMarkers={minimumSpeed=1}
local F,M=VSC.FlightMarkers,VSC.Math
function F.localPath(orientation,velocity)
 if not M.validVector(velocity) or M.length(velocity)<=F.minimumSpeed then return end
 local path=M.rotate(M.conjugate(M.normalize(orientation)),M.unit(velocity))
 if path.z<=0 then return end -- Reverse taxi has no forward flight-path cue.
 return path
end
function F.angles(direction,right)
 if not M.validVector(direction) or direction.z<=1e-6 then return end
 return {x=math.atan2(M.dot(direction,right or M.v(-1,0,0)),direction.z),
  y=math.atan2(direction.y,math.sqrt(direction.x^2+direction.z^2))}
end
function F.directions(body)
 if not body or not body.orientation then return end
 local path=F.localPath(body.orientation,body.velocity)
 return {waterline=M.rotate(body.orientation,M.v(0,0,1)),
  path=path and M.rotate(body.orientation,path) or nil}
end
return F
