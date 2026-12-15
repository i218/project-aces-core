package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
/** A seated aircraft may have no native handheld-weapon ballistic controller. */
@Patch(className="zombie.CombatManager",methodName="calculateHitInfoList",strictMatch=true)
public class PatchAircraftHandgunAim {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) IsoGameCharacter person){
  if(person==null || !AircraftSpeed.registered(person.getVehicle()) || person.getBallisticsController()!=null)return false;
  person.clearHitInfo();person.updateHasTargetFlag();return true;
 }
}
