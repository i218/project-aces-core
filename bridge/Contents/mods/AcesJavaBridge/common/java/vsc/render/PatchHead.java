package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
@Patch(className="viewpoint.input.Eye",methodName="atHead")
public class PatchHead {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) IsoGameCharacter player,@Patch.Argument(1) Object frame){
  try{if(AircraftRender.aircraft(player)==null || AircraftRender.freeCamera(frame)){AircraftCameraFrame.begin(frame,null);return false;}AircraftRender.eye(player,frame);return true;}catch(Throwable t){AircraftRender.failure("animated head bypass",t);return false;}
 }
}
