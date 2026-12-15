package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="setPhysicsActive",strictMatch=true)
public class PatchAircraftStreamingMotion {
 @Patch.OnEnter public static void enter(@Patch.This BaseVehicle v,@Patch.Argument(0) boolean active,@Patch.Argument(value=1,readOnly=false) boolean setStatic){
  try{setStatic=AircraftStreamingMotion.before(v,active,setStatic);}catch(Throwable t){AircraftRender.failure("streaming momentum capture",t);}
 }
 @Patch.OnExit public static void exit(@Patch.This BaseVehicle v){
  try{AircraftStreamingMotion.after(v);}catch(Throwable t){AircraftRender.failure("streaming momentum resume",t);}
 }
}
