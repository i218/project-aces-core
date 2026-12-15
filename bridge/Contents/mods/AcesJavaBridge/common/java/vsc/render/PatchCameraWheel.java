package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.ui.UIManager",methodName="update")
public class PatchCameraWheel {
 @Patch.OnEnter public static void enter() {
  try{AircraftCameraInput.wheel();}catch(Throwable t){AircraftRender.failure("PatchCameraWheel",t);}
 }
}
