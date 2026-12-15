package vsc.render;
import zombie.characters.IsoGameCharacter;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.characters.IsoGameCharacter",methodName="updateUserName",strictMatch=true)
public class PatchAircraftKeyTagScope {
 @Patch.OnEnter public static void enter(@Patch.This IsoGameCharacter player){AircraftKeyTag.enter(player);}
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(){AircraftKeyTag.exit();}
}
