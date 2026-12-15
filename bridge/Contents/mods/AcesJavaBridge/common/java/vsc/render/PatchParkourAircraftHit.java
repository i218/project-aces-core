package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.iso.Vector2;
import zombie.vehicles.BaseVehicle;
@Patch(className="sourcemove.Floors",methodName="onVehicleHitTest",strictMatch=true)
public class PatchParkourAircraftHit {
 @Patch.OnExit public static void exit(@Patch.Argument(0) BaseVehicle v,@Patch.Argument(1) IsoGameCharacter c,@Patch.Return(readOnly=false) Vector2 value){
  // The native body test uses the proposed position. A character jumping
  // from alongside the wing has not reached that position yet.
  if(value!=null && c instanceof zombie.characters.IsoPlayer &&
     AircraftWalkSurface.above(v,c.getNextX(),c.getNextY(),c.getZ()))value=null;
 }
}
