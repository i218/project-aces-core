package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
@Patch(className="viewpoint.input.Eye",methodName="place")
public class PatchEye {
 @Patch.OnExit public static void exit(@Patch.Argument(0) IsoGameCharacter player,@Patch.Argument(1) Object frame){try{AircraftRender.eye(player,frame);}catch(Throwable t){AircraftRender.failure("cockpit eye",t);}}
}
