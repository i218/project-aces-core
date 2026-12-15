require 'VSC/Weapons/Bombs'
require 'VSC/CockpitState'
VSC.Weapons={selected=setmetatable({},{__mode='k'})}
local W,B=VSC.Weapons,VSC.Bombs
function W.mode(v)
 if W.selected[v]then return W.selected[v]end
 local options=W.options(v);local mode=options[1]or 'fox2'
 if #options>0 then W.selected[v]=mode end
 return mode
end
function W.options(v)
 local result={}
 for _,mode in ipairs(VSC.Missiles.modes)do
  local missiles=VSC.Missiles.config(v,mode)
  if missiles and ((VSC.CockpitState and VSC.CockpitState.count(v,mode))or #VSC.Missiles.loaded(v,missiles))>0 then result[#result+1]=mode end
 end
 local c=B.config(v);local present={}
 for _,entry in ipairs(c and B.loaded(v,c)or {})do present[c.types[entry.kind].group or entry.kind]=true end
 for _,kind in ipairs(c and c.order or {})do local count=(VSC.CockpitState and VSC.CockpitState.count(v,kind));if count and count>0 or count==nil and present[kind]then result[#result+1]=kind end end
 return result
end
function W.select(p,kind)
 local v=VSC.Missiles.pilot(p)or B.pilot(p)
 if not v or type(kind)~='string' or (isGamePaused and isGamePaused())then return false end
 local allowed=false
 for _,available in ipairs(W.options(v))do if available==kind then allowed=true;break end end
 if not allowed then return false end
 if isClient()then
  sendClientCommand(p,'VSCWeapons','select',{kind=kind})
 else
  if W.mode(v)~=kind then VSC.Missiles.controllers[v]=nil;VSC.Missiles.remote=nil end
  W.selected[v]=kind
 end
 return true
end
function W.cycle(p)
 local v=VSC.Missiles.pilot(p)or B.pilot(p);if not v then return false end
 local list=W.options(v);local index=0
 for i,kind in ipairs(list)do if kind==W.mode(v)then index=i;break end end
 W.selected[v]=list[#list>0 and index%#list+1 or 1]or 'fox2'
 VSC.Missiles.controllers[v]=nil;VSC.Missiles.remote=nil
 return true
end
function W.request(p,action)
 if action~='cycle'and action~='launch'and action~='next'then return false end
 local v=VSC.Missiles.pilot(p)or B.pilot(p);if not v then return false end
 if isGamePaused and isGamePaused()then return false end
 if isClient()then
  if action=='cycle'then W.cycle(p)end
  sendClientCommand(p,'VSCWeapons',action,{});return true
 end
 if action=='cycle'then return W.cycle(p)end
 local mode=W.mode(v)
 if VSC.Missiles.label(mode)then return VSC.Missiles.request(p,action)end
 return action=='launch'and B.release(p,mode)or false
end
return W
