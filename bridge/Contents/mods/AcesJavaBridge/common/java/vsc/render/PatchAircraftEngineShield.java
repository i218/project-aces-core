package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.VehiclePart;
@Patch(className="zombie.vehicles.VehiclePart",methodName="damage",strictMatch=true)
public class PatchAircraftEngineShield {
 @Patch.OnEnter public static void enter(@Patch.This VehiclePart part,@Patch.Argument(value=0,readOnly=false) int amount){amount=AircraftEngineShield.damage(part,amount);}
}
