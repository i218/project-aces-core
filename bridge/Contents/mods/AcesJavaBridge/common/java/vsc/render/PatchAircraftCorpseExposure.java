package vsc.render;
import zombie.characters.IsoGameCharacter;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.iso.CorpseCount",methodName="getCorpseCount",strictMatch=true)
public class PatchAircraftCorpseExposure {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) IsoGameCharacter player){return AircraftCabin.protectedFromAmbient(player);}
 @Patch.OnExit public static void exit(@Patch.Argument(0) IsoGameCharacter player,@Patch.Return(readOnly=false) int count){if(AircraftCabin.protectedFromAmbient(player))count=0;}
}
