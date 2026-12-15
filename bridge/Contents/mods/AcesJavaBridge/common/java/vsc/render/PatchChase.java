package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.camera.CameraStep",methodName="boom")
public class PatchChase {
 @Patch.OnEnter public static void enter(@Patch.This Object step){try{AircraftRender.prepareChase(step);}catch(Throwable t){AircraftRender.failure("chase range",t);}}
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame){try{AircraftRender.chase(frame);}catch(Throwable t){AircraftRender.failure("chase distance",t);}}
}
