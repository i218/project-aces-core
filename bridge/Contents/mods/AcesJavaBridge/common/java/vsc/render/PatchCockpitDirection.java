package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.input.SeatedView",methodName="turn",strictMatch=true)
public class PatchCockpitDirection {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) Object frame,@Patch.Argument(1) Object vector){
  try{return AircraftCameraFrame.turn(frame,(float[])vector);}catch(Throwable t){AircraftRender.failure("cockpit full rotation",t);return false;}
 }
}
