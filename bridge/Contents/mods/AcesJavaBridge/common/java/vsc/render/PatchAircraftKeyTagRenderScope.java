package vsc.render;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import me.zed_0xff.zombie_buddy.Patch;
/** Single-player builds the key suffix in renderlast, outside updateUserName. */
@Patch(className="zombie.characters.IsoGameCharacter",methodName="renderlast",strictMatch=true)
public class PatchAircraftKeyTagRenderScope {
 @Patch.OnEnter public static void enter(@Patch.This IsoGameCharacter player,@Patch.Local("vscKeyTagOwner") boolean scoped){
  scoped=player instanceof IsoPlayer;if(scoped)AircraftKeyTag.enter(player);
 }
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(@Patch.Local("vscKeyTagOwner") boolean scoped){if(scoped)AircraftKeyTag.exit();}
}
