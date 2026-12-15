package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.iso.IsoCell",methodName="update",strictMatch=true)
public class PatchRayLoadingUpdate {
 @Patch.OnEnter public static void enter(){OrdnanceLoading.update();AircraftRayLoading.update();}
}
