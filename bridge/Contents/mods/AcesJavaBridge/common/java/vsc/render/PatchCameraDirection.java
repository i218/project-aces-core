package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.camera.CameraView",methodName="direction")
public class PatchCameraDirection {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) Object shot,@Patch.Argument(1) float yaw,@Patch.Argument(2) float pitch,@Patch.Argument(3) Object dir,@Patch.Argument(4) Object up) {
  try{return AircraftChase.direction(shot,yaw,pitch,(float[])dir,(float[])up);}catch(Throwable t){AircraftRender.failure("aircraft chase orientation",t);return false;}
 }
}
