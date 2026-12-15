package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoChunk;
@Patch(className="zombie.iso.WorldReuserThread",methodName="addReuseChunk",strictMatch=true)
public class PatchRayLoadingReuse {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) IsoChunk chunk){return OrdnanceLoading.completed(chunk)||AircraftRayLoading.retain(chunk)||AircraftRayLoading.preventReuse(chunk);}
}
