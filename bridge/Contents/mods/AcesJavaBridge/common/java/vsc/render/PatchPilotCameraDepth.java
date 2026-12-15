package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
@Patch(className="zombie.core.skinnedmodel.model.Model",methodName="CharacterModelCameraBegin",strictMatch=true)
public class PatchPilotCameraDepth {
 @Patch.OnExit public static void exit(@Patch.Argument(0) ModelSlotRenderData data) {
  try {PilotRender.alignCamera(data);} catch(Throwable t) {AircraftRender.failure("seated pilot camera depth",t);}
 }
}
