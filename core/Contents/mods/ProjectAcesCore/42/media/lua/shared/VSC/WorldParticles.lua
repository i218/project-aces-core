require 'VSC/Math'
VSC.WorldParticles={items={},limit=128,seed=7}
local P,M=VSC.WorldParticles,VSC.Math
local function random()P.seed=(P.seed*75+74)%65521;return P.seed/65521 end
function P.smoke(point,colour)
 if not M.validVector(point)or not colour then return end
 if #P.items>=P.limit then table.remove(P.items,1)end
 P.items[#P.items+1]={position=M.v(point.x,point.y,point.z),anchor={x=point.x,z=point.z},
  velocity=M.v((random()-.5)*.15,.12,(random()-.5)*.15),age=0,life=5,radius=.18,growth=.28,
  strength=1,kind=2,colour=colour}
end
function P.add(point,velocity,kind,strength)
 if not M.validVector(point) or not M.validVector(velocity) or not M.finite(strength) then return end
 if #P.items>=P.limit then table.remove(P.items,1)end
 local spray=kind=='spray'
 P.items[#P.items+1]={position=M.v(point.x,point.y+.08,point.z),anchor={x=point.x,z=point.z},
  velocity=M.v(-velocity.x*.04+(random()-.5)*.6,spray and .7+random()*.5 or .35,-velocity.z*.04+(random()-.5)*.6),
  age=0,life=spray and .65 or 1.1,radius=spray and .08 or .16,growth=spray and .3 or .65,
  strength=M.clamp(strength,0,1),kind=spray and 1 or 0}
end
function P.step(dt)
 if not M.finite(dt) or dt<0 or dt>.25 then P.items={};return end
 for i=#P.items,1,-1 do local p=P.items[i];p.age=p.age+dt
  if p.age>=p.life then table.remove(P.items,i)
  else
   p.position=M.add(p.position,M.scale(p.velocity,dt))
   if p.kind==1 then p.velocity.y=p.velocity.y-2*dt end
  end
 end
end
function P.appearance(p)
 local t=p.age/p.life
 return p.radius+p.growth*p.age,p.strength*(1-t)^2*math.min(1,t*12)*.55
end
return P
