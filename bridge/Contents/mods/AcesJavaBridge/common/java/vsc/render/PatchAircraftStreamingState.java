package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
/** Observe native substep transitions, including freezes shorter than a CSV sample. */
@Patch(className="zombie.vehicles.BaseVehicle",methodName="checkSurroundingChunks",strictMatch=true)
public class PatchAircraftStreamingState {
 @Patch.OnExit public static void exit(@Patch.This BaseVehicle vehicle){
  try{AircraftStreamingMotion.watch(vehicle);}catch(Throwable error){AircraftRender.failure("streaming transition watchdog",error);}
  try{AircraftTelemetry.streamingState(vehicle);}catch(Throwable ignored){}
 }
}
