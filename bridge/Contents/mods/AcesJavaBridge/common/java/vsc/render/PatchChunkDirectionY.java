package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
@Patch(className="zombie.characters.IsoGameCharacter",methodName="getForwardDirectionY",strictMatch=true)
public class PatchChunkDirectionY {
 @Patch.OnExit public static void exit(@Patch.This IsoGameCharacter player,@Patch.Return(readOnly=false) float value){value=AircraftStreaming.direction(player,value,false);}
}
