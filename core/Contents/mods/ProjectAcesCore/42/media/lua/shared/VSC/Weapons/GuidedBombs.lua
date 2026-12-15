require 'VSC/Weapons/Ballistics'

VSC.GuidedBombs={limit=24000}
local G,M=VSC.GuidedBombs,VSC.Math

function G.point(x,y)
 if not M.finite(x)or not M.finite(y)or math.abs(x)>=10000000 or math.abs(y)>=10000000 then return end
 local world=getWorld and getWorld();local grid=world and world:getMetaGrid()
 if grid and not grid:isValidChunk(math.floor(x/8),math.floor(y/8))then return end
 -- PZ ground floor is z=0. Retain the exact horizontal map click.
 return M.v(x,.15,y)
end

function G.range(body)
 local velocity=body.velocity
 local speed=math.sqrt(velocity.x*velocity.x+velocity.z*velocity.z)
 local height=math.max(0,body.position.y)
 -- Game tuning shared by HUD and authority. This is an abstract glide budget.
 return math.min(G.limit,height*(1.4+.009*math.min(350,speed)))
end

function G.distance(body,point)
 local x,z=body.position.x-point.x,body.position.z-point.z
 return math.sqrt(x*x+z*z)
end

function G.prepare(shot,body,point)
 local speed=math.sqrt(body.velocity.x^2+body.velocity.z^2)
 local glide=math.max(.8,G.distance(body,point)/M.clamp(speed,65,280))
 local terminalY=math.max(point.y,shot.position.y*.15)
 shot.guide={point=point,start=shot.position,glide=glide,terminalY=terminalY,
  duration=glide+math.max(.2,math.sqrt((terminalY-point.y)/6))}
end

function G.advance(shot,dt,trace)
 local route=shot.guide
 local age=math.min(shot.age+dt,shot.age<route.glide and route.glide or route.duration)
 local fraction=math.min(1,age/route.glide)
 local point=M.add(route.start,M.scale(M.sub(route.point,route.start),fraction))
 if age<=route.glide then point.y=route.start.y+(route.terminalY-route.start.y)*fraction*fraction
 else point.y=route.terminalY+(route.point.y-route.terminalY)*(age-route.glide)/(route.duration-route.glide)end
 local hit=trace(shot.position,point,shot)
 if hit and hit.blocked then shot.waiting=true;shot.blocked=hit;return hit,false end
 shot.waiting=false;shot.blocked=nil
 shot.velocity=M.scale(M.sub(point,shot.position),1/math.max(.001,age-shot.age))
 local forward=M.unit(shot.velocity)
 local right=M.unit(M.cross(M.v(0,1,0),forward))
 if M.length(right)>.5 then shot.orientation=M.fromBasis(right,M.cross(forward,right),forward)end
 shot.position=hit and hit.position or point;shot.age=age
 if hit then return hit,false end
 if age>=route.duration then return {position=route.point,face='floor'},false end
 return nil,false
end

return G
