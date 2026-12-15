require "VSC/Motion"
VSC.CockpitInstruments={}
local G,M=VSC.CockpitInstruments,VSC.Math
function G.values(reading,previous)
 if not reading or not M.finite(reading.altitudeM)then return previous or {altitudeFt=0,needle=0,digits={0,0,0},valid=false}end
 if reading.lightingMode==0 then return previous or G.values(nil) end
 local feet=reading.altitudeM/0.3048;local positive=math.max(0,feet)
 return {altitudeFt=feet,needle=(feet%1000)*.36,digits={math.floor(positive/100)%10,math.floor(positive/1000)%10,math.floor(positive/10000)%10},valid=true}
end
function G.visible(values,descriptor)
 if descriptor.flag and (not values or not values.valid)then return false end
 if descriptor.digit then return values and values.digits[descriptor.digit]==descriptor.frame end
 if descriptor.flag=='negative'then return values and values.altitudeFt<0 end
 if descriptor.flag=='below1000'then return values and values.altitudeFt<1000 end
 if descriptor.flag=='below10000'then return values and values.altitudeFt<10000 end
 return true
end
function G.pose(values,descriptor,invertX)
 return VSC.Motion.pose(descriptor.axis or M.v(0,1,0),descriptor.pivot or M.v(),descriptor.needle and values.needle or 0,invertX)
end
return G
