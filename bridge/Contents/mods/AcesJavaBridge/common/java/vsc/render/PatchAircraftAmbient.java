package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.core.skinnedmodel.ModelManager;
/** Snapshot ambient for native shaders and Viewpoint; gameplay squares remain untouched. */
@Patch(className="zombie.core.skinnedmodel.model.ModelSlotRenderData",methodName="init",strictMatch=true)
public class PatchAircraftAmbient {
 @Patch.OnExit public static void exit(@Patch.This ModelSlotRenderData data,@Patch.Argument(0) ModelManager.ModelSlot slot){
  try{AircraftLighting.slot(data);}catch(Throwable t){AircraftRender.failure("aircraft model ambient",t);}
  try{AircraftIsoView.slot(data);}catch(Throwable t){AircraftRender.failure("isometric model height",t);}
  // Native paused views can render the slot without a new Viewpoint scene capture.
  if(zombie.GameTime.isGamePaused() && !data.modelData.isEmpty() && data.modelData.get(0).modelInstance instanceof zombie.core.skinnedmodel.model.VehicleModelInstance root
      && root.object instanceof zombie.vehicles.BaseVehicle vehicle)
   try{AircraftPausedEffects.capture(data,vehicle,true);}catch(Throwable t){AircraftRender.failure("paused native aircraft effects",t);}
 }
}
