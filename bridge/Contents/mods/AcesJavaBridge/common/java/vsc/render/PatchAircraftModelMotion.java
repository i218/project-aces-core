package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="viewpoint.models.VehicleCapture",methodName="capture",strictMatch=true)
public class PatchAircraftModelMotion {
 @Patch.OnEnter public static void enter(@Patch.Argument(0) Object frame,@Patch.Argument(2) BaseVehicle v,@Patch.Local("vscMotionStart") int start) {
  start=-1;try{start=AircraftModelMotion.start(frame,v);}catch(Throwable t){AircraftRender.failure("aircraft motion capture start",t);}
 }
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame,@Patch.Argument(2) BaseVehicle v,@Patch.Local("vscMotionStart") int start,@Patch.Return boolean captured) {
  if(captured)try{AircraftModelMotion.captured(frame,v,start);}catch(Throwable t){AircraftRender.failure("aircraft motion capture",t);}
 }
}
