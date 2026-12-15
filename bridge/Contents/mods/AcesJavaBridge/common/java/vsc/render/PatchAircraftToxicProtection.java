package vsc.render;
import zombie.characters.IsoGameCharacter;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.characters.IsoGameCharacter",methodName="isProtectedFromToxic",strictMatch=true)
public class PatchAircraftToxicProtection {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This IsoGameCharacter player){return AircraftCabin.protectedFromAmbient(player);}
 @Patch.OnExit public static void exit(@Patch.This IsoGameCharacter player,@Patch.Return(readOnly=false) boolean result){if(AircraftCabin.protectedFromAmbient(player))result=true;}
}
