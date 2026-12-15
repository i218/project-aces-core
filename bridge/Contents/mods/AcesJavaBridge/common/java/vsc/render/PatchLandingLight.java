package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter.TorchInfo;
import zombie.vehicles.VehiclePart;
@Patch(className="zombie.characters.IsoGameCharacter$TorchInfo",methodName="set",strictMatch=true)
public class PatchLandingLight {
 @Patch.OnExit public static void exit(@Patch.This TorchInfo info,@Patch.Argument(0) VehiclePart part) {
  try{AircraftLandingLight.correct(info,part);}catch(Throwable t){AircraftRender.failure("aircraft landing light",t);}
 }
}
