package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoObject;
/** Keep aircraft/crew in the native world pass when their logical ground square is culled. */
@Patch(className="zombie.iso.IsoObject",methodName="isOnScreen",strictMatch=true)
public class PatchIsoVisibility {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This IsoObject object,@Patch.Local("vscAircraftVisible") boolean handled) {
  try{handled=AircraftRender.physicallyOnScreen(object);}catch(Throwable t){AircraftRender.failure("isometric physical culling",t);}
  return handled;
 }
 @Patch.OnExit public static void exit(@Patch.Local("vscAircraftVisible") boolean handled,@Patch.Return(readOnly=false) boolean visible) {
  if(handled)visible=true;
 }
}
