package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.core.skinnedmodel.ModelManager;
@Patch(className="zombie.core.skinnedmodel.model.ModelSlotRenderData",methodName="init",strictMatch=true)
public class PatchPilotDepth {
 @Patch.OnExit public static void exit(@Patch.This ModelSlotRenderData data,@Patch.Argument(0) ModelManager.ModelSlot slot) {
  try {PilotRender.align(data);} catch(Throwable t) {AircraftRender.failure("seated pilot depth",t);}
 }
}
