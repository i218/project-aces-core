package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.iso.IsoCell",methodName="Dispose",strictMatch=true)
public class PatchRayLoadingDispose {
 @Patch.OnEnter public static void enter(){OrdnanceLoading.worldClosed();AircraftRayLoading.clear();}
}
