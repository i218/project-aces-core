package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.camera.CameraStep",methodName="lens")
public class PatchCameraLens {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame,@Patch.Argument(2) float aspect){try{AircraftChase.lens(frame,aspect);}catch(Throwable t){AircraftRender.failure("aircraft chase lens",t);}}
}
