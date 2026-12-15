package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="getCurrentSpeedKmHour",strictMatch=true)
public class PatchAircraftVisionSpeed {
 @Patch.OnExit public static void exit(@Patch.This BaseVehicle vehicle,@Patch.Return(readOnly=false) float speed){speed=AircraftVision.speed(vehicle,speed);}
}
