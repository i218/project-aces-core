package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
@Patch(className="zombie.iso.IsoChunkMap",methodName="ProcessChunkPos",strictMatch=true)
public class PatchChunkPrediction {
 @Patch.OnEnter public static void enter(@Patch.Argument(0) IsoGameCharacter player){AircraftStreaming.begin(player);}
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(){AircraftStreaming.end();}
}
