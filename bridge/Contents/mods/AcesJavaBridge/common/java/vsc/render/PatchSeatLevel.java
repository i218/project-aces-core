package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoCamera;
@Patch(className="viewpoint.input.SeatedView",methodName="level")
public class PatchSeatLevel {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame){try{AircraftRender.tilt(frame,AircraftRender.aircraft(IsoCamera.getCameraCharacter()));}catch(Throwable t){AircraftRender.failure("seat tilt",t);}}
}
