package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
/** Use the prepared model ambient, not packed light from a stale logical ground square. */
@Patch(className="viewpoint.models.VehicleCapture",methodName="light",strictMatch=true)
public class PatchViewpointAircraftLight {
 @Patch.OnEnter public static void enter(@Patch.Argument(2) ModelSlotRenderData data,
  @Patch.Argument(value=3,readOnly=false) int packed,@Patch.Argument(value=4,readOnly=false) float sky){
  if(AircraftLighting.adapted(data)){packed=-1;if(AircraftLighting.openSky(data))sky=1f;}
 }
}
