package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="sourcemove.Rides",methodName="over",strictMatch=true)
public class PatchParkourAircraftOver {
 @Patch.OnExit public static void exit(@Patch.Argument(0) BaseVehicle v,@Patch.Argument(1) float x,@Patch.Argument(2) float y,@Patch.Return(readOnly=false) boolean value){value=AircraftWalkSurface.over(v,x,y,value);}
}
