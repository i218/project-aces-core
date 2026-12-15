package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.vehicles.BaseVehicle;
@Patch(className="viewpoint.models.VehicleCapture",methodName="placed",strictMatch=true)
public class PatchCameraModelFrame {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame,@Patch.Argument(1) ModelSlotRenderData slot,@Patch.Argument(2) BaseVehicle vehicle){
  try{AircraftParkedModel.apply(frame,slot,vehicle);}catch(Throwable t){AircraftRender.failure("parked aircraft model",t);}
  try{AircraftPausedEffects.capture(slot,vehicle,zombie.GameTime.isGamePaused());}catch(Throwable t){AircraftRender.failure("paused aircraft effects",t);}
  AircraftExhaustLight.capture(frame,slot,vehicle);
  try{AircraftCameraFrame.align(frame,slot,vehicle);}catch(Throwable t){AircraftRender.failure("camera model snapshot",t);}
 }
}
