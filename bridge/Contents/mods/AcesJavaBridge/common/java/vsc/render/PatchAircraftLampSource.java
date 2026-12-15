package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.VehiclePart;
@Patch(className="viewpoint.light.Headlights",methodName="write",strictMatch=true)
public class PatchAircraftLampSource {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(2) VehiclePart part){return !AircraftLandingLight.allowed(part);}
}
