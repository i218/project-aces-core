package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.camera.ThirdPerson",methodName="behind")
public class PatchCameraBehind {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) zombie.characters.IsoGameCharacter player,@Patch.Argument(1) boolean third) {
  try{return AircraftCameraInput.behind(player,third);}catch(Throwable t){AircraftRender.failure("PatchCameraBehind",t);return false;}
 }
}
