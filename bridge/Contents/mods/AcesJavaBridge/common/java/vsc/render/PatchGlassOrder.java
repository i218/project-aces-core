package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
@Patch(className="zombie.core.skinnedmodel.model.ModelSlotRenderData",methodName="renderVehicle")
public class PatchGlassOrder {
 @Patch.OnEnter public static void enter(@Patch.This ModelSlotRenderData slot){AircraftGlass.order(slot);}
}
