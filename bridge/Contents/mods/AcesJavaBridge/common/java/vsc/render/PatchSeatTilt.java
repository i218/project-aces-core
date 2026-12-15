package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="viewpoint.models.VehicleTilt",methodName="seatView")
public class PatchSeatTilt {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame,@Patch.Argument(1) BaseVehicle vehicle){try{AircraftRender.tilt(frame,vehicle);}catch(Throwable t){AircraftRender.failure("seat relief tilt",t);}}
}
