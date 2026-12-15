package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.render.ModelDraws",methodName="light")
public class PatchInstrumentLight {
 @Patch.OnExit public static void exit(@Patch.This Object draws,@Patch.Argument(0) int index) {
  try{InstrumentRender.light(draws,index);}catch(Throwable t){AircraftRender.failure("instrument lighting",t);}
 }
}
