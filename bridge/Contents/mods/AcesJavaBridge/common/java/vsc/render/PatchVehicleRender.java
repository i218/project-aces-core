package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
import zombie.core.textures.ColorInfo;
import zombie.iso.IsoCamera;
@Patch(className="zombie.vehicles.BaseVehicle",methodName="render")
public class PatchVehicleRender {
 @Patch.OnEnter public static void enter(@Patch.This BaseVehicle vehicle,@Patch.Argument(value=3,readOnly=false) ColorInfo light){
  AircraftRender.seen(vehicle);
  try{light=AircraftLighting.choose(vehicle,light,IsoCamera.frameState.playerIndex);}
  catch(Throwable t){AircraftRender.failure("outdoor aircraft lighting",t);}
 }
}
