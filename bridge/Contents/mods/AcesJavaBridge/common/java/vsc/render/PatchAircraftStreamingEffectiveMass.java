package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="getFudgedMass",strictMatch=true)
public class PatchAircraftStreamingEffectiveMass {
 @Patch.OnExit public static void exit(@Patch.This BaseVehicle vehicle,@Patch.Return(readOnly=false) float mass){
  mass=AircraftStreamingMotion.effectiveMass(vehicle,mass);
 }
}
