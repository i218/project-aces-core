require 'VSC/Weapons/Ballistics'
require 'VSC/Weapons/Geometry'
VSC.BombTrajectory={}
local T,M,B=VSC.BombTrajectory,VSC.Math,VSC.Ballistics
-- Game-scaled linear air resistance. Exact integration keeps prediction and
-- live flight independent of frame rate. No real weapon performance model.
function T.launch(body,station,config)
 local s=VSC.WeaponGeometry.shot(body,{position=station.point,direction=M.v(0,-1,0),muzzleVelocity=config.ejectSpeed})
 s.orientation=body.orientation;s.age=0;s.config=config;return s
end
local function integrate(s,dt,k)
 local g=M.v(0,-B.gravity,0)
 if k<1e-8 then s.position=B.point(s.position,s.velocity,dt);s.velocity=M.add(s.velocity,M.scale(g,dt))
 else
  local decay=math.exp(-k*dt);local f=(1-decay)/k
  s.position=M.add(s.position,M.add(M.scale(s.velocity,f),M.scale(g,(dt-f)/k)))
  s.velocity=M.add(M.scale(s.velocity,decay),M.scale(g,f))
 end
end
local function burst(s,c,old,age,step,ground)
 local drop=old.y-s.position.y
 local fraction=drop>1e-8 and M.clamp((old.y-ground.y-c.cluster.height)/drop,0,1)or 1
 fraction=math.max(fraction,math.max(0,(c.armSeconds-age)/step))
 s.position=M.add(old,M.scale(M.sub(s.position,old),fraction));s.age=age+step*fraction
 return {cluster=true,position=s.position,ground=M.v(s.position.x,ground.y,s.position.z)},false
end
function T.advance(s,dt,trace)
 local c=s.config;local left=math.min(dt,c.lifeSeconds-s.age)
 while left>1e-8 do
  local step=math.min(.1,left);local deploy=c.retardSeconds
  if deploy and s.age<deploy then step=math.min(step,deploy-s.age)end
  local old=s.position;local velocity=s.velocity;local age=s.age
  local retarded=deploy and age>=deploy-1e-8
  integrate(s,step,retarded and c.retardDrag or c.drag);s.age=age+step
  local hit=trace and trace(old,s.position,s)
  if hit then
   if not hit.blocked and c.cluster and hit.position and hit.face=='floor'and old.y>=hit.position.y+c.cluster.height
    and age+step*(hit.t or 1)>=c.armSeconds then return burst(s,c,old,age,step,hit.position)end
   if hit.blocked then s.position=old;s.velocity=velocity;s.age=age;s.waiting=true
   else s.position=hit.position or M.add(old,M.scale(M.sub(s.position,old),hit.t or 1));s.age=age+step*(hit.t or 1);s.waiting=false end
   return hit,false
  end
  s.waiting=false;left=left-step
  if c.cluster and trace and s.age>=c.armSeconds and s.velocity.y<0 then
   local below=trace(s.position,M.add(s.position,M.v(0,-c.cluster.height,0)),s)
   if below and not below.blocked and below.position then
    return burst(s,c,old,age,step,below.position)
   end
  end
 end
 local forward=M.unit(s.velocity)
 if M.length(forward)>.5 then
  local right=M.unit(M.cross(M.v(0,1,0),forward))
  if M.length(right)>.5 then s.orientation=M.fromBasis(right,M.cross(forward,right),forward)end
 end
 return nil,s.age>=c.lifeSeconds
end
function T.predict(body,station,c,trace)
 local s=T.launch(body,station,c)
 -- Bounded work, only requested by the selected-weapon HUD. Above the visible
 -- solution envelope, omit the pipper rather than invent a ground coordinate.
 for i=1,500 do
  local hit,expired=T.advance(s,.1,trace)
  if hit then
   if c.cluster then return hit.cluster and hit.ground or nil,s.age,hit end
   return not hit.blocked and s.position or nil,s.age,hit
  end
  if expired then return end
 end
end
return T
