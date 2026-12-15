package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.*;
@Patch(className="zombie.characters.IsoZombie",methodName="update",strictMatch=true)
public class PatchAircraftZombieTarget {
 @Patch.OnEnter public static void enter(@Patch.This IsoZombie zombie){
  if(zombie.getTarget() instanceof IsoPlayer p && AircraftCrewAltitude.separated(p,zombie)){
   zombie.setTarget(null);
   if(zombie.spottedLast==p)zombie.spottedLast=null;
   if(zombie.soundSourceTarget==p)zombie.soundSourceTarget=null;
  }
 }
}
