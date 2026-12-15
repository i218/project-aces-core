package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
@Patch(className="viewpoint.camera.Director",methodName="pivot")
public class PatchPivot {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame,@Patch.Argument(1) IsoGameCharacter player,@Patch.Argument(3) Object out){try{AircraftRender.pivot(frame,player,(double[])out);}catch(Throwable t){AircraftRender.failure("chase pivot",t);}}
}
