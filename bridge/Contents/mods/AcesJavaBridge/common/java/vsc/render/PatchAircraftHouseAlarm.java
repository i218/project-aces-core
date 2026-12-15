package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.RoomDef;
@Patch(className="zombie.AmbientStreamManager",methodName="doAlarm",strictMatch=true)
public class PatchAircraftHouseAlarm {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) RoomDef room){return AircraftGroundEvents.block(room);}
}
