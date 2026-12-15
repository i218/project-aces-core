package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
/** Track actual world submissions, not isOnScreen eligibility. */
@Patch(className="zombie.characters.IsoGameCharacter",methodName="render",strictMatch=true)
public class PatchIsoCrewRender {
 @Patch.OnEnter public static void enter(@Patch.This IsoGameCharacter character,@Patch.Argument(0) float x,@Patch.Argument(1) float y,@Patch.Argument(2) float z,@Patch.Argument(3) zombie.core.textures.ColorInfo light,@Patch.Argument(4) boolean attached,@Patch.Argument(5) boolean outlines,@Patch.Argument(6) zombie.core.opengl.Shader shader){AircraftRender.seenCrew(character);}
}
