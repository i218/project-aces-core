package vsc.render;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.vehicles.BaseVehicle;

@Patch(className="local.pzvr.VehicleSteering", methodName="capture", strictMatch=true)
public class PatchPzvrCockpitCapture {
    @Patch.OnExit
    public static void capture(@Patch.Argument(0) Object frame,
                               @Patch.Argument(1) ModelSlotRenderData slot,
                               @Patch.Argument(2) BaseVehicle vehicle) {
        PzvrCockpit.capture(frame, slot, vehicle);
    }
}
