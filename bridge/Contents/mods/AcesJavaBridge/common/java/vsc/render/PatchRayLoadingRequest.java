package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.*;
@Patch(className="zombie.iso.IsoChunkMap",methodName="LoadChunkForLater",strictMatch=true)
public class PatchRayLoadingRequest {
 @Patch.OnExit public static void exit(@Patch.This IsoChunkMap map,@Patch.Return IsoChunk chunk,
  @Patch.Argument(0) int x,@Patch.Argument(1) int y,@Patch.Argument(2) int localX,@Patch.Argument(3) int localY){AircraftRayLoading.requested(map,chunk);}
}
