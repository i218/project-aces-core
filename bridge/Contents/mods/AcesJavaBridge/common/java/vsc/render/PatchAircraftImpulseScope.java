package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="applyImpulseGeneric",strictMatch=true)
public class PatchAircraftImpulseScope {
 @Patch.OnEnter public static void enter(@Patch.This BaseVehicle vehicle,@Patch.Argument(0) float x,@Patch.Argument(1) float y,@Patch.Argument(2) float z,@Patch.Argument(3) float dx,@Patch.Argument(4) float dy,@Patch.Argument(5) float dz,@Patch.Argument(6) float amount){AircraftImpulseLog.enter(vehicle);}
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(){AircraftImpulseLog.exit();}
}
