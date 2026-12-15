package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="sourcemove.Rides",methodName="roofZ",strictMatch=true)
public class PatchParkourAircraftRoof {
 @Patch.OnExit public static void exit(@Patch.Argument(0) BaseVehicle v,@Patch.Return(readOnly=false) float value){value=AircraftWalkSurface.roof(v,value);}
}
