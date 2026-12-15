package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
/** Do not run native old-chunk rescue while a seated client's map catches up. */
@Patch(className="zombie.vehicles.BaseVehicle",methodName="update")
public final class PatchAircraftTeleport {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This BaseVehicle vehicle){return AircraftTeleport.held(vehicle);}
}
