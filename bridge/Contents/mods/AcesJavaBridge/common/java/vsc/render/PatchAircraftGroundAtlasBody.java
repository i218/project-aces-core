package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.inventory.InventoryItem;
import zombie.iso.IsoGridSquare;
@Patch(className="zombie.core.skinnedmodel.model.WorldItemModelDrawer",methodName="renderAtlasTexture",strictMatch=true)
public class PatchAircraftGroundAtlasBody {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) InventoryItem item,@Patch.Argument(1) IsoGridSquare square,@Patch.Argument(2) float x,@Patch.Argument(3) float y,@Patch.Argument(4) float z,@Patch.Argument(5) float f,@Patch.Argument(6) float angle,@Patch.Argument(7) boolean caching){return AircraftGroundOutline.owned(item);}
}
