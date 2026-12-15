package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.vehicles.BaseVehicle;
/** Camera height only: never changes the player's logical floor or the physical aircraft. */
@Patch(className="zombie.iso.IsoCamera$FrameState",methodName="calculateCameraZ",strictMatch=true)
public class PatchIsoCameraHeight {
 @Patch.OnExit public static void exit(@Patch.Argument(0) IsoGameCharacter character,@Patch.Return(readOnly=false) float height) {
  BaseVehicle v=AircraftRender.aircraft(character);
  if(v!=null && !AircraftRender.viewpointEnabled()) {
   float physical=AircraftRender.altitude(v);
   if(Float.isFinite(physical))height=AircraftIsoView.heightFor(v,physical*AircraftRender.HEIGHT_SCALE)/AircraftRender.HEIGHT_SCALE;
  }
 }
}
