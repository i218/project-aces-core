package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.debug.DebugType;
@Patch(className="zombie.debug.DebugType",methodName="println",strictMatch=true)
public class PatchAircraftImpulseLog {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This DebugType type,@Patch.Argument(0) String format,@Patch.Argument(1) Object[] arguments){
  return AircraftImpulseLog.suppress(type,format,arguments);
 }
}
