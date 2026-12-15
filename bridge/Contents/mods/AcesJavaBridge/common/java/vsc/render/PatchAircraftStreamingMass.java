package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="updateTotalMass",strictMatch=true)
public class PatchAircraftStreamingMass {
 @Patch.OnExit public static void exit(@Patch.This BaseVehicle vehicle){
  try{AircraftStreamingMotion.massChanged(vehicle);}catch(Throwable t){AircraftRender.failure("streaming hold mass",t);}
 }
}
