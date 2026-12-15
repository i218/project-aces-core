package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.input.Camera",methodName="eye",strictMatch=true)
public class PatchCameraEye {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame,@Patch.Argument(2) Object out){
  try{AircraftCameraFrame.eye(frame,(float[])out);}catch(Throwable t){AircraftRender.failure("fixed snapshot cockpit eye",t);}
 }
}
