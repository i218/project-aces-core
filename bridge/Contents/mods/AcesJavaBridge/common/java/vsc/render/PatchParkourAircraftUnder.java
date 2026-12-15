package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoCell;
import zombie.vehicles.BaseVehicle;
@Patch(className="sourcemove.Rides",methodName="roofUnder",strictMatch=true)
public class PatchParkourAircraftUnder {
 @Patch.OnExit public static void exit(@Patch.Argument(0) IsoCell cell,@Patch.Argument(1) float x,@Patch.Argument(2) float y,@Patch.Argument(3) double feet,@Patch.Argument(5) double reach,@Patch.Argument(6) Object out,@Patch.Return(readOnly=false) BaseVehicle value){value=AircraftWalkSurface.under(cell,x,y,feet,reach,(float[])out,value);}
}
