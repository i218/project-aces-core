package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
/** Guard the target as well as the shooter: airborne crew can lack a controller. */
@Patch(className="zombie.CombatManager",methodName="isHittableBallisticsTarget",strictMatch=true)
public class PatchAircraftBallisticTarget {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) IsoGameCharacter target){
  return target!=null && AircraftSpeed.registered(target.getVehicle()) && target.getBallisticsController()==null;
 }
}
