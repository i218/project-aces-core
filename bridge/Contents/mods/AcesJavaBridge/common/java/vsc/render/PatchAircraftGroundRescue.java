package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
import zombie.core.physics.Transform;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="setWorldTransform",strictMatch=true)
public class PatchAircraftGroundRescue {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This BaseVehicle v,@Patch.Argument(0) Transform requested){
  return AircraftStreamingMotion.rejectGroundRescue(v,requested);
 }
}
