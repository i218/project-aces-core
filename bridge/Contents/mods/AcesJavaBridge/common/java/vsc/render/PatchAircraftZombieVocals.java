package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.*;
@Patch(className="zombie.characters.ZombieVocalsManager",methodName="shouldPlay",strictMatch=true)
public class PatchAircraftZombieVocals {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) IsoZombie zombie){return AircraftCrewAltitude.silent(zombie);}
 @Patch.OnExit public static void exit(@Patch.Argument(0) IsoZombie zombie,@Patch.Return(readOnly=false) boolean result){if(AircraftCrewAltitude.silent(zombie))result=false;}
}
