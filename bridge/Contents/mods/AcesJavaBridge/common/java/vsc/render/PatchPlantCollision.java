package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoObject;
import zombie.iso.Vector2;
import zombie.vehicles.BaseVehicle;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="testCollisionWithObject",strictMatch=true)
public class PatchPlantCollision {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This BaseVehicle vehicle,@Patch.Argument(0) IsoObject object,@Patch.Argument(1) float radius,@Patch.Argument(2) Vector2 out) {
  try{return AircraftCollision.separated(vehicle,object);}catch(Throwable t){AircraftRender.failure("plant height collision",t);return false;}
 }
}
