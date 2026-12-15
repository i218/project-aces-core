package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="updateVelocityMultiplier")
public class PatchAircraftSpeed {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This BaseVehicle vehicle){return AircraftSpeed.uncap(vehicle);}
}
