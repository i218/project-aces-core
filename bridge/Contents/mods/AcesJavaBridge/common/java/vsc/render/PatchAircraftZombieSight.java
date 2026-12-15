package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.*;
import zombie.iso.IsoMovingObject;
@Patch(className="zombie.characters.IsoZombie",methodName="spotted",strictMatch=true)
public class PatchAircraftZombieSight {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This IsoZombie zombie,@Patch.Argument(0) IsoMovingObject target){
  return target instanceof IsoPlayer p && AircraftCrewAltitude.separated(p,zombie);
 }
}
