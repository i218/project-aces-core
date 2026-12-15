package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.render.VehiclePass",methodName="gbuffer",strictMatch=true)
public class PatchAircraftVehicleVelocity {
 @Patch.OnEnter public static void enter(@Patch.This Object pass,@Patch.Argument(0) Object context,@Patch.Local("vscVelocityEnabled") boolean enabled){
  enabled=false;try{enabled=AircraftModelMotion.vehicleVelocity(pass,context,true);}catch(Throwable t){AircraftRender.failure("aircraft vehicle motion output",t);}
 }
 @Patch.OnExit public static void exit(@Patch.This Object pass,@Patch.Argument(0) Object context,@Patch.Local("vscVelocityEnabled") boolean enabled){
  if(enabled)try{AircraftModelMotion.vehicleVelocity(pass,context,false);}catch(Throwable t){AircraftRender.failure("restore vehicle motion output",t);}
 }
}
