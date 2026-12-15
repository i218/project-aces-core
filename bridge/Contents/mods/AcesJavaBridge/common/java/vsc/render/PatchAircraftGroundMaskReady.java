package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoObject;
import zombie.iso.objects.IsoWorldInventoryObject;
import zombie.core.Core;
@Patch(className="zombie.iso.fboRenderChunk.FBORenderObjectOutline$Drawer2",methodName="initWorldInventoryObject",strictMatch=true)
public class PatchAircraftGroundMaskReady {
 @Patch.OnExit public static void exit(@Patch.Argument(0) IsoObject object,@Patch.Return(readOnly=false) boolean ready){
  // While the real mask is being prepared, do not substitute an inventory icon.
  if(Core.getInstance().isOption3DGroundItem() && object instanceof IsoWorldInventoryObject world && AircraftGroundOutline.owned(world.getItem()))ready=true;
 }
}
