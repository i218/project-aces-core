package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.input.Look",methodName="turnTo")
public class PatchCameraRecenter {
 @Patch.OnEnter(skipOn=true) public static boolean enter() {
  try{return AircraftCameraInput.recenter();}catch(Throwable t){AircraftRender.failure("PatchCameraRecenter",t);return false;}
 }
}
