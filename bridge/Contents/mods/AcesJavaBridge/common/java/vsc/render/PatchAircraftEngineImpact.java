package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
/** Snapshot before native crash damages the hood; scope ends even on exceptions. */
@Patch(className="zombie.vehicles.BaseVehicle",methodName="crash",strictMatch=true)
public class PatchAircraftEngineImpact {
 @Patch.OnEnter public static void enter(@Patch.This BaseVehicle vehicle,@Patch.Argument(0) float severity,@Patch.Argument(1) boolean front){AircraftEngineShield.begin(vehicle);}
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(@Patch.This BaseVehicle vehicle){AircraftEngineShield.end(vehicle);}
}
