package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
@Patch(className="zombie.characters.IsoGameCharacter",methodName="update",strictMatch=true)
public class PatchAircraftGroundEventScope {
 @Patch.OnEnter public static void enter(@Patch.This IsoGameCharacter chr){AircraftGroundEvents.enter(chr);}
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(){AircraftGroundEvents.exit();}
}
