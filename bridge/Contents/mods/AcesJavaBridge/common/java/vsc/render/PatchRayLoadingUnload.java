package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoChunkMap;
@Patch(className="zombie.iso.IsoChunkMap",methodName="Unload",strictMatch=true)
public class PatchRayLoadingUnload {
 @Patch.OnEnter public static void enter(@Patch.This IsoChunkMap map){AircraftRayLoading.unloading(map);}
}
